using CorrectEqn.Core;
using System;
using System.Linq;
using System.Text.RegularExpressions;
using System.Windows.Forms;
using System.Xml.Linq;
using Word = Microsoft.Office.Interop.Word;

namespace CorrectEqn;

internal static class LatexSelectionConverter
{
    internal static void Convert(Word.Application application)
    {
        var context = "";
        var recordOpen = false;
        var insertionAttempted = false;
        string originalXml = null;
        Word.Range story = null;
        Word.Document document = null;
        var start = 0;
        var end = 0;
        try
        {
            var range = application.Selection.Range.Duplicate;
            if (!IsPlainText(range)) { ShowError("文字列のみを選択してください。"); return; }
            document = range.Document;
            start = range.Start;
            end = range.End;
            context = range.Text.Replace('\r', '\n').Replace('\v', '\n').Replace('\t', ' ');
            var input = LatexInputReader.Read(context, CoversWholeParagraphs(range));
            context = input.Body;
            var paragraph = OmmlConverter.Convert(input);
            var package = FlatOpcPackage.Create(paragraph);
            XNamespace w = "http://schemas.openxmlformats.org/wordprocessingml/2006/main";
            var hasNumbers = paragraph.Descendants(w + "instrText").Any();
            var first = range.Paragraphs[1];
            var style = first.get_Style();
            var format = first.Format.Duplicate;
            var paragraphCount = document.Paragraphs.Count;
            story = range.Duplicate;
            story.Expand(Word.WdUnits.wdStory);
            originalXml = story.WordOpenXML;
            application.UndoRecord.StartCustomRecord("LaTeX → 数式");
            recordOpen = true;
            insertionAttempted = true;
            range.InsertXML(package);
            if (document.Paragraphs.Count > paragraphCount)
            {
                var mark = document.Range(start, start).Paragraphs[1].Range.End - 1;
                document.Range(mark, mark + 1).Delete();
            }
            var restored = document.Range(start, start).Paragraphs[1];
            restored.set_Style(style);
            restored.Format = format;
            if (hasNumbers)
            {
                foreach (Word.Field field in document.StoryRanges[Word.WdStoryType.wdMainTextStory].Fields)
                    if (field.Type == Word.WdFieldType.wdFieldSequence
                        && Regex.IsMatch(field.Code.Text, @"^\s*SEQ\s+Equation(?=\s|$)", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant)) field.Update();
            }
            application.UndoRecord.EndCustomRecord();
            recordOpen = false;
        }
        catch (LatexConversionException exception)
        {
            ShowError(Describe(exception, context));
        }
        catch (Exception exception)
        {
            try
            {
                if (recordOpen) { application.UndoRecord.EndCustomRecord(); recordOpen = false; }
                // InsertXML can throw either before or after changing Word. Do not undo
                // a previous user action if this custom record made no changes.
                if (insertionAttempted && story.WordOpenXML != originalXml)
                {
                    object count = 1;
                    document.Undo(ref count);
                    document.Range(start, end).Select();
                }
            }
            catch (Exception rollbackException)
            {
                ShowError("変換中に予期しないエラーが発生しました。\n" + exception.Message + "\n" + rollbackException.Message);
                return;
            }
            ShowError("変換中に予期しないエラーが発生しました。\n" + exception.Message);
        }
        finally
        {
            if (recordOpen)
            {
                try { application.UndoRecord.EndCustomRecord(); }
                catch (Exception exception) { ShowError("変換中に予期しないエラーが発生しました。\n" + exception.Message); }
            }
        }
    }

    private static bool IsPlainText(Word.Range range)
    {
        if (range.Start == range.End || range.OMaths.Count != 0 || range.Fields.Count != 0
            || range.Tables.Count != 0 || range.InlineShapes.Count != 0) return false;
        XNamespace w = "http://schemas.openxmlformats.org/wordprocessingml/2006/main";
        var xml = XElement.Parse(range.WordOpenXML);
        if (xml.Descendants(w + "body").Descendants().Any(element => element.Name == w + "drawing"
            || element.Name == w + "pict" || element.Name == w + "object")) return false;
        // Word's range collections can omit a field or table when only part of it is
        // selected. Inspect its enclosing story as well, using range intersection.
        var story = range.Duplicate;
        story.Expand(Word.WdUnits.wdStory);
        foreach (Word.Field field in story.Fields)
            if (field.Code.Start - 1 < range.End && field.Result.End + 1 > range.Start) return false;
        foreach (Word.Table table in story.Tables)
            if (table.Range.Start < range.End && table.Range.End > range.Start) return false;
        foreach (Word.OMath math in story.OMaths)
            if (math.Range.Start < range.End && math.Range.End > range.Start) return false;
        return range.Text is not null;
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
            LatexErrorKind.Empty => "変換する LaTeX が選択されていません。",
            LatexErrorKind.UnsupportedCommand => "対応していないコマンドです: " + exception.Detail,
            LatexErrorKind.UnsupportedEnvironment => "対応していない環境です: " + exception.Detail,
            LatexErrorKind.UnbalancedGroup => @"括弧（{ } / \begin…\end / \left…\right）の対応が取れていません。",
            LatexErrorKind.MissingArgument => "引数が不足しています: " + exception.Detail,
            LatexErrorKind.InvalidDelimiter => "区切り記号として使えない文字です。",
            LatexErrorKind.DoubleScript => "上付き・下付きが二重になっています。{} で囲んでください。",
            LatexErrorKind.MisplacedToken => "この位置には書けない記号・コマンドです。",
            LatexErrorKind.DisplayRequiresWholeParagraph => "別行立て数式は段落全体を選択してから変換してください。",
            _ => exception.Message,
        };
        var position = Math.Max(0, Math.Min(exception.Position, source.Length));
        var start = Math.Max(0, position - 20);
        return message + "\n" + source.Substring(start, position - start) + "⟨ここ⟩"
            + source.Substring(position, Math.Min(20, source.Length - position));
    }

    private static void ShowError(string message) => MessageBox.Show(message, "CorrectEqn", MessageBoxButtons.OK, MessageBoxIcon.Error);
}
