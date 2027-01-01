using CorrectEqn.Core;
using CorrectEqn.Core.Latex;
using CorrectEqn.Core.Numbering;
using CorrectEqn.Diagnostics;
using CorrectEqn.Numbering;
using CorrectEqn.UI;
using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Xml.Linq;
using Word = Microsoft.Office.Interop.Word;

namespace CorrectEqn.Conversion;

internal sealed class InsertionState
{
    private readonly int start;
    private readonly int end;
    private readonly string selectedText;
    private readonly Word.Range story;
    private readonly Word.WdStoryType storyType;
    private readonly int storyLength;
    private readonly (int Start, int Tail) insertionWindow;
    private readonly int paragraphCount;
    private bool? hasNextParagraphInNote;
    private bool recordOpen;
    private bool insertionAttempted;
    // The inserted content. Word moves this range with edits before it, such as renumbered fields.
    private Word.Range inserted;

    internal Word.Document Document { get; }

    internal InsertionState(Word.Range range)
    {
        this.Document = range.Document;
        this.start = range.Start;
        this.end = range.End;
        this.selectedText = range.Text;
        this.story = range.Duplicate;
        this.storyType = range.StoryType;
        this.storyLength = StoryLength();
        var paragraphs = TrackedText.FinalParagraphs(range).Paragraphs;
        this.insertionWindow = CountingWindow(paragraphs[1], paragraphs[paragraphs.Count], this.storyLength);
        this.paragraphCount = ParagraphCount();
        DebugLog.Write(() => $"InsertionState: range {this.start}-{this.end}, story {this.storyType}, story length {this.storyLength}, paragraphs {this.paragraphCount}");
    }

    private bool NeedsTemporaryParagraph(Word.Paragraph lastParagraph)
    {
        // Note ranges are reliable only before the edit. This check protects the content as well as the caret,
        // so a failure must stop the conversion rather than silently skip the temporary paragraph.
        this.hasNextParagraphInNote = HasNextParagraphInNote(lastParagraph);
        return (this.storyType == Word.WdStoryType.wdFootnotesStory
            || this.storyType == Word.WdStoryType.wdEndnotesStory) && this.hasNextParagraphInNote == false;
    }

    private static void HandleWordRefusals(Action insert)
    {
        try
        {
            insert();
        }
        catch (COMException exception) when (unchecked((uint)exception.ErrorCode) is 0x800A1801 or 0x800A17EC or 0x800A11FD)
        {
            throw new InsertionRefusedException(UiStrings.Current.InsertionRefused, exception);
        }
    }

    internal void Insert(Word.Application application, Word.Range range, string package, bool display) =>
        HandleWordRefusals(() => InsertCore(application, range, package, display));

    private void InsertCore(Word.Application application, Word.Range range, string package, bool display)
    {
        var lastParagraph = LastFinalParagraph(range);
        var needsTemporaryParagraph = NeedsTemporaryParagraph(lastParagraph);
        var split = range.Revisions.Cast<Word.Revision>().Any(TrackedText.LeftOut);
        var paragraphEnd = lastParagraph.Range.End;
        var separateDisplay = display && split && (this.end == paragraphEnd
            || this.end == paragraphEnd - 1 && (needsTemporaryParagraph || paragraphEnd == this.storyLength));
        Word.Document scratch = null;
        string templatePath = null;
        try
        {
            // InsertXML's extra paragraph mark ends a run-level control, stranding any
            // following text or tracked deletion outside it. Copy only the equation instead.
            if (!display && range.ParentContentControl?.Type == Word.WdContentControlType.wdContentControlRichText)
            {
                WriteScratchTemplate(out templatePath);
                scratch = application.Documents.Add(Template: templatePath, Visible: false);
                scratch.Range(0, 0).InsertXML(package);
            }
            application.UndoRecord.StartCustomRecord(UiStrings.Current.UndoEntry);
            this.recordOpen = true;
            this.insertionAttempted = true;
            InsertPackage(range, package, paragraphEnd, needsTemporaryParagraph, display, split, separateDisplay, scratch);
        }
        finally
        {
            CloseScratch(scratch, templatePath);
        }
        var retainedParagraph = needsTemporaryParagraph && display && !separateDisplay;
        if (needsTemporaryParagraph && display) this.hasNextParagraphInNote = true;
        // Read the story length afresh: a Range kept from before shrinks when its end is replaced.
        // The retained empty paragraph is outside the converted content.
        this.inserted = range.Duplicate;
        this.inserted.SetRange(this.start, this.end + StoryLength() - this.storyLength - (retainedParagraph ? 1 : 0));
        DebugLog.Write(() => $"Inserted: story length {StoryLength()}, paragraphs {ParagraphCount()}, range {this.inserted.Start}-{this.inserted.End}");
    }

    private static void WriteScratchTemplate(out string templatePath)
    {
        const string resource = "CorrectEqn.Resources.ScratchTemplate.dotx";
        using var template = typeof(InsertionState).Assembly.GetManifestResourceStream(resource)
            ?? throw new InvalidOperationException($"Missing embedded resource {resource}.");
        var path = Path.Combine(Path.GetTempPath(), "CorrectEqn-" + Guid.NewGuid().ToString("N") + ".dotx");
        using var file = File.Open(path, FileMode.CreateNew, FileAccess.Write);
        // Only delete a file we created, even if copying or closing the stream fails.
        templatePath = path;
        template.CopyTo(file);
    }

    private static void CloseScratch(Word.Document scratch, string templatePath)
    {
        try
        {
            scratch?.Close(Word.WdSaveOptions.wdDoNotSaveChanges);
        }
        catch (Exception exception)
        {
            DebugLog.Exception(exception);
        }
        if (templatePath is null) return;
        try
        {
            File.Delete(templatePath);
        }
        catch (Exception exception)
        {
            DebugLog.Exception(exception);
        }
    }

    private void InsertPackage(Word.Range range, string package, int paragraphEnd, bool needsTemporaryParagraph,
        bool display = false, bool split = false, bool separateDisplay = false, Word.Document scratch = null)
    {
        // A replacement can collapse the range too. Only an original caret qualifies.
        var trackedInlineCaret = !display && this.start == this.end && this.Document.TrackRevisions;
        if (needsTemporaryParagraph)
        {
            // Not InsertParagraphAfter: when another note follows, its paragraph goes to the start of that note.
            var endOfContent = paragraphEnd - 1;
            StoryRange(endOfContent, endOfContent).InsertBefore("\r");
            if (ParagraphCount() <= this.paragraphCount)
                throw new InvalidOperationException("Could not add the temporary paragraph inside the note.");
            // Keep the original replacement bounds even if Word expanded the range when adding the paragraph.
            range.SetRange(this.start, this.end);
        }
        if (separateDisplay)
        {
            // Keep the XML paragraph intact. Delete the old mark along with the visible source,
            // but never replace a story's mandatory final mark or a cell boundary.
            var cell = ConversionTarget.CellAt(range, this.start);
            var limit = needsTemporaryParagraph ? paragraphEnd : cell?.End ?? this.storyLength;
            range.SetRange(this.start, Math.Min(this.end, limit - 1));
        }
        PrepareReplacement(range, split);
        if (scratch is not null)
            range.FormattedText = scratch.Range(0, scratch.Paragraphs[1].Range.End - 1).FormattedText;
        else if (trackedInlineCaret)
            InsertTrackedInlinePackage(range, package);
        else
            range.InsertXML(package);
        if (!separateDisplay)
            RemoveExtraParagraphMark(this.paragraphCount + (needsTemporaryParagraph ? 1 : 0));
        else if (needsTemporaryParagraph)
        {
            // Keep the guard inside the note until InsertXML has finished. The XML now
            // supplies the equation's mark and the original note boundary ends the empty line.
            var guard = paragraphEnd + (StoryLength() - this.storyLength) - 2;
            StoryRange(guard, guard + 1).Text = "";
        }
        if (needsTemporaryParagraph && !display)
        {
            var mark = LastFinalParagraph(StoryRange(this.start, this.start)).Range.End - 1;
            // Range.Delete applies Word's smart spacing to adjacent text.
            StoryRange(mark, mark + 1).Text = "";
            if (ParagraphCount() != this.paragraphCount)
                throw new InvalidOperationException("Could not remove the temporary paragraph inside the note.");
        }
    }

    private void InsertTrackedInlinePackage(Word.Range range, string package)
    {
        // InsertXML can mark the old paragraph mark as deleted as well as inserting its own.
        var mark = LastFinalParagraph(range).Range.End - 1;
        var wasDeleted = StoryRange(mark, mark + 1).Revisions.Cast<Word.Revision>()
            .Any(revision => revision.Type == Word.WdRevisionType.wdRevisionDelete);
        var length = StoryLength();
        range.InsertXML(package);
        if (wasDeleted) return;

        // Follow the original mark and leave any deletion merged with other text alone.
        mark += StoryLength() - length;
        var original = StoryRange(mark, mark + 1);
        if (original.Text != "\r") return;
        foreach (Word.Revision revision in original.Revisions)
        {
            if (revision.Type != Word.WdRevisionType.wdRevisionDelete) continue;
            var part = revision.Range;
            if (part.Start != mark || part.End != mark + 1) continue;
            revision.Reject();
            return;
        }
    }

    // Leave earlier deletions in place. Editing from the end keeps the remaining bounds valid.
    private void PrepareReplacement(Word.Range range, bool collapse = false)
    {
        // Word can report an adjacent revision at a caret, which has nothing to replace.
        if (range.Start == range.End || range.Revisions.Count == 0) return;
        var parts = TrackedText.FinalPieces(range).Select(part => (part.Start, part.End)).ToList();
        // InsertXML over a whole physical paragraph's text can take its deleted mark too.
        // For split equations insert at a point, even when that boundary is hidden.
        for (var i = parts.Count - 1; i >= (collapse ? 0 : 1); i--)
        {
            var (start, end) = parts[i];
            // Range.Delete applies Word's smart spacing to adjacent text.
            StoryRange(start, end).Text = "";
        }
        range.SetRange(parts[0].Start, collapse ? parts[0].Start : parts[0].End);
    }

    // Edits leave the text before the preceding paragraph and after the following one unchanged.
    private static (int Start, int Tail) CountingWindow(Word.Paragraph first, Word.Paragraph last, int storyLength)
    {
        var start = first.Previous()?.Range.Start ?? 0;
        var end = last.Next()?.Range.End ?? storyLength;
        return (start, storyLength - end);
    }

    private int ParagraphCount() => ParagraphCount(this.insertionWindow);

    private int ParagraphCount((int Start, int Tail) window)
    {
        var end = StoryLength() - window.Tail;
        var range = StoryRange(window.Start, end);
        var count = range.Paragraphs.Count;
        // Word's paragraph count minus marks inside left-out revisions. In Simple and No Markup,
        // Word already excludes deleted marks, so only differences between calls in the same view are meaningful.
        foreach (Word.Revision revision in range.Revisions)
        {
            if (!TrackedText.LeftOut(revision)) continue;
            var part = revision.Range;
            var start = Math.Max(window.Start, part.Start);
            var stop = Math.Min(end, part.End);
            if (start < stop) count -= StoryRange(start, stop).Text?.Count(c => c == '\r') ?? 0;
        }
        return count;
    }

    private static Word.Paragraph LastFinalParagraph(Word.Range range)
    {
        var paragraphs = TrackedText.FinalParagraphs(range).Paragraphs;
        return paragraphs[paragraphs.Count];
    }

    private Word.Range WholeStory()
    {
        var whole = this.story.Duplicate;
        whole.Expand(Word.WdUnits.wdStory);
        return whole;
    }

    private int StoryLength() => WholeStory().End;

    private Word.Range StoryRange(int start, int end) => TrackedText.Slice(this.story, start, end);

    private static void ClearReplacedMath(Word.Range range)
    {
        // Word also reports math at a caret touching an equation.
        var first = range.Start;
        if (first != range.End && range.OMaths.Count > 0)
        {
            // Writing the replacement directly would leave it inside the math zone.
            range.Text = "";
            range.SetRange(first, first);
        }
    }

    private int InsertText(Word.Application application, Word.Range range, string text)
    {
        // Word reports both ends of an equation at a caret, but only the end absorbs new text.
        // Reading WordOpenXML inside the custom record would split the undo step.
        var afterMath = this.start == this.end && range.OMaths.Cast<Word.OMath>().Any(math => math.Range.End == this.start);
        // With Track Changes on, a cleared display equation stays as a deletion, and text written next to it would join its
        // math zone.
        var trackedMath = this.start != this.end && this.Document.TrackRevisions
            && range.OMaths.Cast<Word.OMath>().Any(math => math.Type == Word.WdOMathType.wdOMathDisplay);
        var source = afterMath || trackedMath ? range.Paragraphs[1].Range.WordOpenXML : null;
        application.UndoRecord.StartCustomRecord(UiStrings.Current.UndoEntry);
        this.recordOpen = true;
        this.insertionAttempted = true;
        if (!afterMath && !trackedMath)
        {
            PrepareReplacement(range);
            ClearReplacedMath(range);
            var first = range.Start;
            range.Text = text;
            return first;
        }

        // A run without direct formatting takes the paragraph style and stays outside math.
        var w = OpenXmlNamespaces.WordprocessingML;
        var run = new XElement(w + "r", new XElement(w + "t", new XAttribute(XNamespace.Xml + "space", "preserve"), text));
        var package = FlatOpcPackage.Create(new XElement(w + "p", run), source);
        var lastParagraph = LastFinalParagraph(range);
        InsertPackage(range, package, lastParagraph.Range.End, NeedsTemporaryParagraph(lastParagraph));
        range.SetRange(this.start, this.start + text.Length);
        return this.start;
    }

    internal void InsertReference(Word.Application application, Word.Range range, string name, EquationReferenceStyle style) =>
        HandleWordRefusals(() => InsertReferenceCore(application, range, name, style));

    private void InsertReferenceCore(Word.Application application, Word.Range range, string name, EquationReferenceStyle style)
    {
        DebugLog.Write(() => $"InsertReference: bookmark {name}, style {style}");
        var parenthesized = style == EquationReferenceStyle.Parenthesized;
        // \* CHARFORMAT keeps the field result plain text in the placeholder's formatting.
        var first = InsertText(application, range, parenthesized ? "(X)" : "X");
        var placeholderStart = first + (parenthesized ? 1 : 0);
        var placeholder = StoryRange(placeholderStart, placeholderStart + 1);
        // Word adds the spaces around the code.
        var code = EquationFields.ReferenceCode(name, style == EquationReferenceStyle.Page);
        var field = placeholder.Fields.Add(placeholder, Word.WdFieldType.wdFieldEmpty, code.Trim(), false);
        field.Update();
        DebugLog.Write(() => $"InsertReference: code {field.Code.Start}-{field.Code.End}, result {field.Result.Start}-{field.Result.End}");
        // Right after the field end mark (and the closing parenthesis), typed text is outside the field.
        TryMoveCaret(() => Select(range, field.Result.End + 1 + (parenthesized ? 1 : 0)));
        DebugLog.Write(() => $"InsertReference: caret {application.Selection.Start}-{application.Selection.End}");
    }

    internal void InsertLogo(Word.Application application, Word.Range range, TexLogo logo) =>
        HandleWordRefusals(() => InsertLogoCore(application, range, logo));

    private void InsertLogoCore(Word.Application application, Word.Range range, TexLogo logo)
    {
        // Only the characters are needed until Word has applied the replacement's inherited font.
        var first = InsertText(application, range, string.Concat(logo.Letters(2).Select(letter => letter.Character)));
        var size = StoryRange(first, first + 1).Font.Size;
        DebugLog.Write(() => $"InsertLogo: {logo.Kind}, size {size}");
        var letters = logo.Letters((int)Math.Round(2 * size));
        // Leave the final X untouched so typing continues in the original formatting.
        for (var i = 0; i < letters.Count - 1; i++)
        {
            var letter = letters[i];
            var font = StoryRange(first + i, first + i + 1).Font;
            if (font.Size != letter.HalfPoints / 2f) font.Size = letter.HalfPoints / 2f;
            if (font.Position != letter.Position) font.Position = letter.Position;
            // Word truncates spacing towards zero. Go a quarter of a twentieth past the target.
            if (Math.Round(font.Spacing * 20) != letter.Spacing)
                font.Spacing = (letter.Spacing + (Math.Sign(letter.Spacing) * 0.25f)) / 20f;
        }
        TryMoveCaret(() => Select(range, first + letters.Count));
    }

    internal Word.OMath InsertedEquation()
    {
        var maths = this.inserted.OMaths;
        DebugLog.Write(() => $"InsertedEquation: OMath count {maths.Count}");
        // With Track Changes on, a replaced equation stays in the range as a deletion after the new one.
        for (var i = maths.Count; i >= 1; i--)
            if (TrackedText.FinalPieces(maths[i].Range).Any()) return maths[i];
        return null;
    }

    // Leaves the caret where writing continues (spec 20261211-caret-after-conversion).
    // The LaTeX decides inline or display: Word shows an inline equation alone in its paragraph as display.
    // Only adding a paragraph changes the document, so only its failure reaches the caller and rolls the
    // conversion back; a failure to move the caret leaves the conversion and the caret as they are.
    internal void PlaceCaretAfterEquation(Word.Application application, bool display)
    {
        Word.OMath math = null;
        var addParagraph = false;
        TryMoveCaret(() =>
        {
            math = InsertedEquation();
            if (math is null) return;
            DebugLog.Write(() => $"PlaceCaretAfterEquation: chosen OMath {math.Range.Start}-{math.Range.End}, type {math.Type}");
            if (!display)
            {
                DebugLog.Write(() => "PlaceCaretAfterEquation: inline");
                // A caret set at the equation's end is still inside it; one move right leaves the equation
                // without changing the position.
                Select(this.inserted, math.Range.End);
                application.Selection.MoveRight(Word.WdUnits.wdCharacter, 1);
                return;
            }
            // Typing in a display equation's paragraph would make it inline, so continue in the next paragraph.
            var paragraph = LastFinalParagraph(math.Range);
            addParagraph = !HasNextParagraphInSameContainer(paragraph);
            DebugLog.Write(() => $"PlaceCaretAfterEquation: {(addParagraph ? "added paragraph" : "next paragraph")}");
            if (!addParagraph) SelectNextParagraph(paragraph);
        });
        if (addParagraph)
        {
            // Renumbering fields may have shifted either boundary of the insertion window.
            var paragraph = LastFinalParagraph(math.Range);
            var window = CountingWindow(paragraph, paragraph, StoryLength());
            var paragraphsBefore = ParagraphCount(window);
            paragraph.Range.InsertParagraphAfter();
            if (ParagraphCount(window) <= paragraphsBefore)
            {
                // Word can silently ignore InsertParagraphAfter at the end of a non-final comment.
                var endOfContent = LastFinalParagraph(math.Range).Range.End - 1;
                StoryRange(endOfContent, endOfContent).InsertBefore("\r");
            }
            TryMoveCaret(() => SelectNextParagraph(LastFinalParagraph(math.Range)));
        }
        DebugLog.Write(() => $"PlaceCaretAfterEquation: final selection {application.Selection.Start}-{application.Selection.End}");
    }

    // Moving the caret only adds convenience: on failure the caret stays where Word left it, without a message.
    private static void TryMoveCaret(Action move)
    {
        try
        {
            move();
        }
        catch (Exception exception)
        {
            DebugLog.Exception(exception);
            // The conversion itself succeeded; keep it.
        }
    }

    // Selects a caret in the story of the given range.
    private static void Select(Word.Range story, int position)
    {
        var caret = story.Duplicate;
        caret.SetRange(position, position);
        caret.Select();
    }

    private IEnumerable<Word.Range> NextPieces(Word.Paragraph paragraph)
    {
        var start = paragraph.Range.End;
        // A range reaching the end-of-cell mark leaves out revisions from Range.Revisions (see WORD-BEHAVIOR.md).
        var cell = ConversionTarget.CellAt(paragraph.Range, paragraph.Range.Start);
        var length = cell is null ? StoryLength() : cell.End - 1;
        for (long size = 64; start < length; size *= 2)
        {
            var end = (int)Math.Min(start + size, length);
            foreach (var piece in TrackedText.FinalPieces(StoryRange(start, end)))
            {
                yield return piece;
                yield break;
            }
            if (end == length) break;
        }
        if (cell is not null) yield return StoryRange(length, length);
    }

    private void SelectNextParagraph(Word.Paragraph paragraph)
    {
        var next = NextPieces(paragraph).First();
        // Paragraphs can include a hidden prefix of deleted LaTeX and its paragraph mark.
        Select(this.inserted, next.Start);
    }

    private bool HasNextParagraphInSameContainer(Word.Paragraph paragraph)
    {
        var cell = ConversionTarget.CellAt(paragraph.Range, paragraph.Range.Start);
        if (cell is not null) return paragraph.Range.End < cell.End;
        var next = NextPieces(paragraph).FirstOrDefault();
        if (next is null || ConversionTarget.CellAt(next, next.Start) is not null) return false;
        // A left-out equation that ends where the next paragraph's text starts, such as a deleted equation before a note's
        // final mark, would take typed text.
        if (StoryRange(next.Start, next.Start).OMaths.Cast<Word.OMath>().Any(math => math.Range.End == next.Start)) return false;
        return this.hasNextParagraphInNote ?? true;
    }

    // Null means the story is not a note or comment; other stories keep their existing caret rules.
    private static bool? HasNextParagraphInNote(Word.Paragraph paragraph)
    {
        var range = paragraph.Range;
        if (range.StoryType is not Word.WdStoryType.wdFootnotesStory
            and not Word.WdStoryType.wdEndnotesStory
            and not Word.WdStoryType.wdCommentsStory) return null;
        var next = paragraph.Next();
        if (next is null) return false;
        // Notes and comments share a story, but the caret must stay in the individual container.
        switch (range.StoryType)
        {
            case Word.WdStoryType.wdFootnotesStory:
                foreach (Word.Footnote note in range.Document.Footnotes)
                    if (ContainsStart(note.Range, range)) return ContainsStart(note.Range, next.Range);
                return false;
            case Word.WdStoryType.wdEndnotesStory:
                foreach (Word.Endnote note in range.Document.Endnotes)
                    if (ContainsStart(note.Range, range)) return ContainsStart(note.Range, next.Range);
                return false;
            case Word.WdStoryType.wdCommentsStory:
                foreach (Word.Comment comment in range.Document.Comments)
                    if (ContainsStart(comment.Range, range)) return ContainsStart(comment.Range, next.Range);
                return false;
            default:
                return null;
        }
    }

    private static bool ContainsStart(Word.Range container, Word.Range range) =>
        range.InStory(container) && container.Start <= range.Start && range.Start < container.End;

    private void RemoveExtraParagraphMark(int expectedParagraphCount)
    {
        if (ParagraphCount() <= expectedParagraphCount) return;
        var mark = LastFinalParagraph(StoryRange(this.start, this.start)).Range.End - 1;
        // Range.Delete applies Word's smart spacing to adjacent text.
        StoryRange(mark, mark + 1).Text = "";
    }

    internal void EndRecord(Word.Application application)
    {
        if (!this.recordOpen) return;
        application.UndoRecord.EndCustomRecord();
        this.recordOpen = false;
    }

    internal void Rollback(Word.Application application)
    {
        EndRecord(application);
        // InsertXML can throw either before or after changing Word. Do not undo
        // a previous user action if this custom record made no changes.
        if (!this.insertionAttempted || !HasChanges())
        {
            DebugLog.Write(() => "Rollback: undo false");
            return;
        }
        object count = 1;
        var undone = this.Document.Undo(ref count);
        DebugLog.Write(() => $"Rollback: undo {undone}");
        StoryRange(this.start, this.end).Select();
    }

    private bool HasChanges() => StoryLength() != this.storyLength
        || StoryRange(this.start, this.end).Text != this.selectedText;
}
