using CorrectEqn.Core;
using System;
using System.Collections.Generic;
using System.Linq;
using System.Text;
using System.Windows.Forms;
using System.Xml.Linq;
using Word = Microsoft.Office.Interop.Word;

namespace CorrectEqn;

internal static class LatexSelectionConverter
{
    internal static void Convert(Word.Application application)
    {
        var context = "";
        InsertionState insertion = null;
        try
        {
            var range = application.Selection.Range.Duplicate;
            DebugLog.WriteConversionStart(() => $"Convert: selection {range.Start}-{range.End}, story {range.StoryType}");
            if (range.StoryType == Word.WdStoryType.wdCommentsStory)
            {
                DebugLog.Write(() => "Refused: comment");
                ShowError(UiStrings.Current.ConversionInComment);
                return;
            }
            TrimEndOfCellMark(range);
            if (!MacroFile.TryLoad(out var macros))
            {
                DebugLog.Write(() => "Refused: macro file not usable");
                return;
            }
            var fromCaret = range.Start == range.End;
            if (fromCaret)
            {
                range = FindMathAtCaret(range);
                if (range is null)
                {
                    DebugLog.Write(() => "Refused: no math at the caret");
                    ShowError(UiStrings.Current.NoMathAtCursor);
                    return;
                }
            }
            else if (!IsPlainText(range))
            {
                DebugLog.Write(() => "Refused: selection is not plain text");
                ShowError(UiStrings.Current.SelectionNotPlainText);
                return;
            }
            DebugLog.Write(() => $"Resolved: range {range.Start}-{range.End}, source {(fromCaret ? "caret" : "selection")}, LaTeX: {DebugLog.OneLine(range.Text)}");
            var reference = EquationReference.TryRead(range.Text);
            if (reference is not null)
            {
                if (!EquationLabels.TryGetBookmarkName(reference.Label, out var name))
                {
                    DebugLog.Write(() => $"Refused: label too long: {reference.Label}");
                    ShowError(string.Format(UiStrings.Current.LabelTooLong, reference.Label));
                    return;
                }
                if (!range.Document.Bookmarks.Exists(name))
                {
                    DebugLog.Write(() => $"Refused: undefined reference: {reference.Label}");
                    ShowError(string.Format(UiStrings.Current.ReferenceUndefined, reference.Label));
                    return;
                }
                insertion = new InsertionState(range);
                insertion.InsertReference(application, range, name, reference.Style);
                insertion.EndRecord(application);
                return;
            }
            var paragraph = ReadEquation(range, macros, ref context);
            if (IsDisplay(paragraph))
            {
                var paragraphs = range.Duplicate;
                paragraphs.SetRange(range.Paragraphs[1].Range.Start,
                    range.Paragraphs[range.Paragraphs.Count].Range.End);
                if (paragraphs.ShapeRange.Count != 0)
                {
                    DebugLog.Write(() => "Refused: display math in a paragraph with a shape anchor");
                    ShowError(UiStrings.Current.DisplayWithShapeAnchor);
                    return;
                }
            }
            if (range.StoryType != Word.WdStoryType.wdMainTextStory && HasAutomaticNumber(paragraph))
            {
                DebugLog.Write(() => "Refused: automatic number outside the main text");
                ShowError(UiStrings.Current.AutomaticNumberOutsideMainText);
                return;
            }
            foreach (var label in EquationLabels.Of(paragraph))
            {
                EquationLabels.TryGetBookmarkName(label, out var name);
                if (!range.Document.Bookmarks.Exists(name)) continue;
                DebugLog.Write(() => $"Refused: label already used: {label}");
                ShowError(string.Format(UiStrings.Current.LabelAlreadyUsed, label));
                return;
            }
            var package = FlatOpcPackage.Create(paragraph, range.Paragraphs[1].Range.WordOpenXML);
            insertion = new InsertionState(range);
            insertion.Insert(application, range, package, IsDisplay(paragraph));
            UpdateEquationNumbers(insertion.Document, paragraph);
            insertion.PlaceCaretAfterEquation(application, IsDisplay(paragraph));
            insertion.EndRecord(application);
        }
        catch (LatexConversionException exception)
        {
            DebugLog.Exception(exception);
            ShowError(Describe(exception, context));
        }
        catch (Exception exception)
        {
            DebugLog.Exception(exception);
            ReportInsertionFailure(application, insertion, exception);
        }
        finally
        {
            CloseRecord(application, insertion);
        }
    }

    private static Word.Range FindMathAtCaret(Word.Range selection)
    {
        var paragraph = selection.Paragraphs[1].Range;
        var contentStart = paragraph.Start;
        var contentEnd = paragraph.End - 1;
        var caret = selection.Start;
        if (caret < contentStart || caret > contentEnd) return null;

        var obstacles = new List<(int Start, int End)>();
        foreach (Word.OMath math in paragraph.OMaths)
            AddObstacle(math.Range.Start, math.Range.End);
        foreach (Word.Field field in paragraph.Fields)
            AddObstacle(field.Code.Start - 1, field.Result.End + 1);
        foreach (Word.Shape shape in paragraph.ShapeRange)
        {
            var anchor = shape.Anchor;
            AddObstacle(anchor.Start, anchor.End);
        }
        var merged = new List<(int Start, int End)>();
        foreach (var obstacle in obstacles.OrderBy(item => item.Start))
        {
            if (merged.Count == 0 || merged[merged.Count - 1].End < obstacle.Start)
                merged.Add(obstacle);
            else
            {
                var (start, end) = merged[merged.Count - 1];
                merged[merged.Count - 1] = (start, Math.Max(end, obstacle.End));
            }
        }

        var text = new StringBuilder();
        var pieces = new List<(int DocumentStart, int TextStart, int Length)>();
        var mappedCaret = -1;
        var position = contentStart;
        foreach (var (start, end) in merged)
        {
            if (start < caret && caret < end) return null;
            if (!AppendPiece(position, start)) return null;
            text.Append(LatexMathLocator.Obstacle);
            position = end;
        }
        if (!AppendPiece(position, contentEnd) || mappedCaret < 0) return null;

        var source = text.ToString();
        var found = LatexMathLocator.Find(source, mappedCaret) ?? EquationReference.Find(source, mappedCaret);
        if (found is not { } located) return null;
        foreach (var (documentStart, textStart, length) in pieces)
        {
            if (textStart > located.Start || located.End > textStart + length) continue;
            var result = selection.Duplicate;
            result.SetRange(documentStart + located.Start - textStart,
                documentStart + located.End - textStart);
            return result.Text == source.Substring(located.Start, located.End - located.Start) && IsPlainText(result)
                ? result : null;
        }
        return null;

        void AddObstacle(int start, int end)
        {
            start = Math.Max(start, contentStart);
            end = Math.Min(end, contentEnd);
            if (start < end) obstacles.Add((start, end));
        }

        bool AppendPiece(int start, int end)
        {
            var piece = selection.Duplicate;
            piece.SetRange(start, end);
            var value = piece.Text ?? "";
            if (value.Length != end - start) return false;
            if (start <= caret && caret <= end) mappedCaret = text.Length + caret - start;
            pieces.Add((start, text.Length, end - start));
            text.Append(value);
            return true;
        }
    }

    private static XElement ReadEquation(Word.Range range, LatexMacros macros, ref string context)
    {
        context = range.Text.Replace('\r', '\n').Replace('\v', '\n').Replace('\t', ' ');
        var input = LatexInputReader.Read(context, CoversWholeParagraphs(range));
        context = input.Body;
        DebugLog.Write(() => $"ReadEquation: mode {input.Mode}");
        try
        {
            return OmmlConverter.Convert(input, macros);
        }
        catch (LatexConversionException exception) when (exception.Kind != LatexErrorKind.NestingLimit)
        {
            DebugLog.Exception(exception);
            var approximate = OmmlConverter.ConvertApproximately(input, macros);
            if (approximate.Approximations.Count == 0) throw;
            var accepted = ConfirmApproximation(approximate);
            DebugLog.Write(() => $"ReadEquation: mode {input.Mode}, approximation offered true, accepted {accepted}");
            if (!accepted) throw;
            return approximate.Paragraph;
        }
    }

    private static bool ConfirmApproximation(ApproximateConversion conversion)
    {
        var lines = conversion.Approximations.Select(entry =>
            entry.Original + " → " + (entry.Kind switch
            {
                ApproximationKind.StyleSizeOnly => UiStrings.Current.ApproximationStyleSizeOnly,
                ApproximationKind.StyleSizePartly => UiStrings.Current.ApproximationStyleSizePartly,
                ApproximationKind.StyleNotApplied => UiStrings.Current.ApproximationStyleNotApplied,
                ApproximationKind.OperatorSizeNotApplied => UiStrings.Current.ApproximationOperatorSizeNotApplied,
                _ => entry.Replacement.Length == 0 ? UiStrings.Current.ApproximationRemoved : entry.Replacement,
            }));
        var message = UiStrings.Current.ApproximationIntro + "\n\n"
            + string.Join("\n", lines);
        if (conversion.Approximations.Any(entry => entry.Command is @"\color" or @"\textcolor"))
            message += "\n\n" + UiStrings.Current.ApproximationColor;
        message += "\n" + UiStrings.Current.ApproximationQuestion;
        return MessageBox.Show(message, "CorrectEqn", MessageBoxButtons.YesNo, MessageBoxIcon.Question) == DialogResult.Yes;
    }

    private static bool IsDisplay(XElement paragraph)
    {
        XNamespace m = "http://schemas.openxmlformats.org/officeDocument/2006/math";
        return paragraph.Element(m + "oMathPara") is not null;
    }

    private static bool HasAutomaticNumber(XElement paragraph)
    {
        XNamespace w = "http://schemas.openxmlformats.org/wordprocessingml/2006/main";
        return paragraph.Descendants(w + "instrText").Any();
    }

    private static void UpdateEquationNumbers(Word.Document document, XElement paragraph)
    {
        if (!HasAutomaticNumber(paragraph)) return;
        foreach (Word.Field field in document.StoryRanges[Word.WdStoryType.wdMainTextStory].Fields)
        {
            if (field.Type == Word.WdFieldType.wdFieldSequence
                && field.Code.Text == @" SEQ Equation \* ARABIC " && field.Code.OMaths.Count > 0)
            {
                field.Update();
            }
        }
        foreach (Word.Range first in document.StoryRanges)
        {
            for (var story = first; story is not null; story = story.NextStoryRange)
            {
                foreach (Word.Field field in story.Fields)
                    if (field.Type == Word.WdFieldType.wdFieldRef && IsReferenceCode(field.Code.Text)) field.Update();
            }
        }
    }

    private const string ReferenceCodeStart = " REF ";
    private const string ReferenceCodeEnd = @" \h \* CHARFORMAT ";

    private static string ReferenceCode(string bookmarkName) => ReferenceCodeStart + bookmarkName + ReferenceCodeEnd;

    private static bool IsReferenceCode(string code)
    {
        if (code.Length <= ReferenceCodeStart.Length + ReferenceCodeEnd.Length
            || !code.StartsWith(ReferenceCodeStart, StringComparison.Ordinal)
            || !code.EndsWith(ReferenceCodeEnd, StringComparison.Ordinal)) return false;
        var name = code.Substring(ReferenceCodeStart.Length, code.Length - ReferenceCodeStart.Length - ReferenceCodeEnd.Length);
        return EquationLabels.LabelOf(name) is not null;
    }

    private static void ReportInsertionFailure(Word.Application application, InsertionState insertion, Exception exception)
    {
        var message = UiStrings.Current.UnexpectedError + "\n" + exception.Message;
        try
        {
            insertion?.Rollback(application);
        }
        catch (Exception rollbackException)
        {
            DebugLog.Exception(rollbackException);
            message += "\n" + rollbackException.Message;
        }
        ShowError(message);
    }

    private static void CloseRecord(Word.Application application, InsertionState insertion)
    {
        try
        {
            insertion?.EndRecord(application);
        }
        catch (Exception exception)
        {
            DebugLog.Exception(exception);
            ShowError(UiStrings.Current.UnexpectedError + "\n" + exception.Message);
        }
    }

    private sealed class InsertionState
    {
        private readonly int start;
        private readonly int end;
        private readonly string selectedText;
        private readonly Word.Range story;
        private readonly Word.WdStoryType storyType;
        private readonly int storyLength;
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
            this.paragraphCount = WholeStory().Paragraphs.Count;
            DebugLog.Write(() => $"InsertionState: range {this.start}-{this.end}, story {this.storyType}, story length {this.storyLength}, paragraphs {this.paragraphCount}");
        }

        internal void Insert(Word.Application application, Word.Range range, string package, bool display)
        {
            // Note ranges are reliable only before the edit. This check protects the content as well as the caret,
            // so a failure must stop the conversion rather than silently skip the temporary paragraph.
            var lastParagraph = range.Paragraphs[range.Paragraphs.Count];
            this.hasNextParagraphInNote = HasNextParagraphInNote(lastParagraph);
            var needsTemporaryParagraph = (this.storyType == Word.WdStoryType.wdFootnotesStory
                || this.storyType == Word.WdStoryType.wdEndnotesStory) && this.hasNextParagraphInNote == false;
            application.UndoRecord.StartCustomRecord(UiStrings.Current.UndoEntry);
            this.recordOpen = true;
            this.insertionAttempted = true;
            if (needsTemporaryParagraph)
            {
                // Not InsertParagraphAfter: when another note follows, its paragraph goes to the start of that note.
                var endOfContent = lastParagraph.Range.End - 1;
                StoryRange(endOfContent, endOfContent).InsertBefore("\r");
                if (WholeStory().Paragraphs.Count <= this.paragraphCount)
                    throw new InvalidOperationException("Could not add the temporary paragraph inside the note.");
                // Keep the original replacement bounds even if Word expanded the range when adding the paragraph.
                range.SetRange(this.start, this.end);
            }
            range.InsertXML(package);
            RemoveExtraParagraphMark(this.paragraphCount + (needsTemporaryParagraph ? 1 : 0));
            if (needsTemporaryParagraph && !display)
            {
                var mark = StoryRange(this.start, this.start).Paragraphs[1].Range.End - 1;
                StoryRange(mark, mark + 1).Delete();
                if (WholeStory().Paragraphs.Count != this.paragraphCount)
                    throw new InvalidOperationException("Could not remove the temporary paragraph inside the note.");
            }
            var retainedParagraph = needsTemporaryParagraph && display;
            if (retainedParagraph) this.hasNextParagraphInNote = true;
            // Read the story length afresh: a Range kept from before shrinks when its end is replaced.
            // The retained empty paragraph is outside the converted content.
            this.inserted = range.Duplicate;
            this.inserted.SetRange(this.start, this.end + StoryLength() - this.storyLength - (retainedParagraph ? 1 : 0));
            DebugLog.Write(() => $"Inserted: story length {StoryLength()}, paragraphs {WholeStory().Paragraphs.Count}, range {this.inserted.Start}-{this.inserted.End}");
        }

        private Word.Range WholeStory()
        {
            var whole = this.story.Duplicate;
            whole.Expand(Word.WdUnits.wdStory);
            return whole;
        }

        private int StoryLength() => WholeStory().End;

        private Word.Range StoryRange(int start, int end)
        {
            var range = this.story.Duplicate;
            range.SetRange(start, end);
            return range;
        }

        internal void InsertReference(Word.Application application, Word.Range range, string name, EquationReferenceStyle style)
        {
            DebugLog.Write(() => $"InsertReference: bookmark {name}, style {style}");
            application.UndoRecord.StartCustomRecord(UiStrings.Current.UndoEntry);
            this.recordOpen = true;
            this.insertionAttempted = true;
            // Replacing the text keeps the formatting of its first character; the field then replaces a one-character
            // placeholder and takes that formatting over. \* CHARFORMAT keeps the result plain text in it.
            var parenthesized = style == EquationReferenceStyle.Parenthesized;
            range.Text = parenthesized ? "(X)" : "X";
            var placeholderStart = this.start + (parenthesized ? 1 : 0);
            var placeholder = StoryRange(placeholderStart, placeholderStart + 1);
            // Word adds the spaces around the code, giving exactly ReferenceCode(name).
            var field = placeholder.Fields.Add(placeholder, Word.WdFieldType.wdFieldEmpty, ReferenceCode(name).Trim(), false);
            field.Update();
            DebugLog.Write(() => $"InsertReference: code {field.Code.Start}-{field.Code.End}, result {field.Result.Start}-{field.Result.End}");
            // Right after the field end mark (and the closing parenthesis), typed text is outside the field.
            TryMoveCaret(() => Select(range, field.Result.End + 1 + (parenthesized ? 1 : 0)));
            DebugLog.Write(() => $"InsertReference: caret {application.Selection.Start}-{application.Selection.End}");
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
                var maths = this.inserted.OMaths;
                DebugLog.Write(() => $"PlaceCaretAfterEquation: OMath count {maths.Count}");
                if (maths.Count == 0) return;
                math = maths[maths.Count];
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
                addParagraph = !HasNextParagraphInSameContainer(math.Range.Paragraphs[1]);
                DebugLog.Write(() => $"PlaceCaretAfterEquation: {(addParagraph ? "added paragraph" : "next paragraph")}");
                if (!addParagraph) Select(this.inserted, math.Range.Paragraphs[1].Next().Range.Start);
            });
            if (addParagraph)
            {
                var paragraphsBefore = WholeStory().Paragraphs.Count;
                math.Range.Paragraphs[1].Range.InsertParagraphAfter();
                if (WholeStory().Paragraphs.Count <= paragraphsBefore)
                {
                    // Word can silently ignore InsertParagraphAfter at the end of a non-final comment.
                    var endOfContent = math.Range.Paragraphs[1].Range.End - 1;
                    StoryRange(endOfContent, endOfContent).InsertBefore("\r");
                }
                TryMoveCaret(() => Select(this.inserted, math.Range.Paragraphs[1].Next().Range.Start));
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

        private bool HasNextParagraphInSameContainer(Word.Paragraph paragraph)
        {
            var cell = CellAt(paragraph.Range, paragraph.Range.Start);
            if (cell is not null) return paragraph.Range.End < cell.End;
            var next = paragraph.Next();
            if (next is null || CellAt(next.Range, next.Range.Start) is not null) return false;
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
            if (WholeStory().Paragraphs.Count > expectedParagraphCount)
            {
                var mark = StoryRange(this.start, this.start).Paragraphs[1].Range.End - 1;
                StoryRange(mark, mark + 1).Delete();
            }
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

    private static bool IsPlainText(Word.Range range)
    {
        if (range.Start == range.End || range.OMaths.Count != 0 || range.Fields.Count != 0
            || range.InlineShapes.Count != 0 || range.ShapeRange.Count != 0) return false;
        var insideCell = IsInsideOneCell(range);
        if (!insideCell && (range.Tables.Count != 0
            || range.Text?.IndexOf('\a') >= 0
            || CellAt(range, range.Start) is not null
            || CellAt(range, range.End - 1) is not null)) return false;
        XNamespace w = "http://schemas.openxmlformats.org/wordprocessingml/2006/main";
        var xml = XElement.Parse(range.WordOpenXML);
        if (xml.Descendants(w + "body").Descendants().Any(element => element.Name == w + "drawing"
            || element.Name == w + "pict" || element.Name == w + "object")) return false;
        // Word's range collections can omit a field or table when only part of it is
        // selected. Inspect its enclosing paragraphs as well, using range intersection.
        var paragraphs = range.Duplicate;
        paragraphs.Expand(Word.WdUnits.wdParagraph);
        foreach (Word.Field field in paragraphs.Fields)
            if (field.Code.Start - 1 < range.End && field.Result.End + 1 > range.Start) return false;
        foreach (Word.Table table in paragraphs.Tables)
            if (!insideCell && table.Range.Start < range.End && table.Range.End > range.Start) return false;
        foreach (Word.OMath math in paragraphs.OMaths)
            if (math.Range.Start < range.End && math.Range.End > range.Start) return false;
        return range.Text is not null;
    }

    private static Word.Range CellAt(Word.Range range, int position)
    {
        var point = range.Duplicate;
        point.SetRange(position, position);
        // At an end-of-row mark Word reports a table but no cell (Cells[1] throws).
        return (bool)point.Information[Word.WdInformation.wdWithInTable] && point.Cells.Count != 0
            ? point.Cells[1].Range : null;
    }

    private static void TrimEndOfCellMark(Word.Range range)
    {
        if (range.Start == range.End) return;
        var cell = CellAt(range, range.End - 1);
        if (cell is not null && range.End == cell.End && range.Start >= cell.Start)
            range.End = cell.End - 1;
    }

    private static bool IsInsideOneCell(Word.Range range)
    {
        var first = CellAt(range, range.Start);
        if (first is null || range.Start < first.Start || range.End > first.End - 1
            || range.Text?.IndexOf('\a') >= 0) return false;
        // Probe the last included position, not the next cell at an exclusive end.
        // Matching endpoints plus no cell marks also excludes nested table structure.
        var last = CellAt(range, range.End - 1);
        return last is not null && first.Start == last.Start && first.End == last.End;
    }

    private static bool CoversWholeParagraphs(Word.Range range)
    {
        var first = range.Paragraphs[1].Range;
        var last = range.Paragraphs[range.Paragraphs.Count].Range;
        var before = range.Duplicate;
        before.SetRange(first.Start, range.Start);
        var after = range.Duplicate;
        after.SetRange(Math.Min(range.End, last.End - 1), last.End - 1);
        return string.IsNullOrWhiteSpace(before.Text) && string.IsNullOrWhiteSpace(after.Text);
    }

    private static string Describe(LatexConversionException exception, string source)
    {
        var message = exception.Kind switch
        {
            LatexErrorKind.DuplicateLabel => string.Format(UiStrings.Current.DuplicateLabel, exception.Detail),
            LatexErrorKind.LabelTooLong => string.Format(UiStrings.Current.LabelTooLong, exception.Detail),
            LatexErrorKind.Empty => UiStrings.Current.Empty,
            LatexErrorKind.UnsupportedColor => string.Format(UiStrings.Current.UnsupportedColor, exception.Detail),
            LatexErrorKind.UnsupportedCommand => string.Format(UiStrings.Current.UnsupportedCommand, exception.Detail),
            LatexErrorKind.UnsupportedEnvironment => string.Format(UiStrings.Current.UnsupportedEnvironment, exception.Detail),
            LatexErrorKind.UnbalancedGroup => UiStrings.Current.UnbalancedGroup,
            LatexErrorKind.MissingArgument => string.Format(UiStrings.Current.MissingArgument, exception.Detail),
            LatexErrorKind.UnclosedOptionalArgument => string.Format(UiStrings.Current.UnclosedOptionalArgument, exception.Detail),
            LatexErrorKind.UnclosedDelimiter => string.Format(UiStrings.Current.UnclosedDelimiter, exception.Detail),
            LatexErrorKind.InvalidDelimiter => UiStrings.Current.InvalidDelimiter,
            LatexErrorKind.DoubleScript => UiStrings.Current.DoubleScript,
            LatexErrorKind.MisplacedToken => UiStrings.Current.MisplacedToken,
            LatexErrorKind.DisplayRequiresWholeParagraph => UiStrings.Current.DisplayRequiresWholeParagraph,
            LatexErrorKind.MacroExpansionLimit => UiStrings.Current.MacroExpansionLimit,
            LatexErrorKind.NestingLimit => UiStrings.Current.NestingLimit,
            _ => exception.Message,
        };
        return message + "\n" + ErrorContext(source, exception.Position);
    }

    internal static string ErrorContext(string source, int errorPosition)
    {
        var position = Math.Max(0, Math.Min(errorPosition, source.Length));
        var start = Math.Max(0, position - 20);
        return source.Substring(start, position - start) + UiStrings.Current.ErrorPositionMarker
            + source.Substring(position, Math.Min(20, source.Length - position));
    }

    internal static void ShowError(string message) => MessageBox.Show(message, "CorrectEqn", MessageBoxButtons.OK, MessageBoxIcon.Error);
}
