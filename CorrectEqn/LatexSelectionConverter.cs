using CorrectEqn.Core;
using System;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Text;
using System.Text.RegularExpressions;
using System.Windows.Forms;
using System.Xml.Linq;
using Word = Microsoft.Office.Interop.Word;

namespace CorrectEqn;

internal static class LatexSelectionConverter
{
    private static string MacroPath => Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "CorrectEqn", "macros.tex");

    internal static void EditMacros()
    {
        try
        {
            var path = MacroPath;
            Directory.CreateDirectory(Path.GetDirectoryName(path));
            if (!File.Exists(path))
            {
                File.WriteAllText(path, """
                    % CorrectEqn のマクロ定義ファイルです。
                    % \newcommand・\renewcommand・\DeclareMathOperator で定義できます。
                    % 保存すると、次の変換から使われます。
                    % 例:
                    % \newcommand{\R}{\mathbb{R}}
                    % \newcommand{\abs}[1]{\left|#1\right|}
                    % \DeclareMathOperator{\tr}{tr}
                    """ + Environment.NewLine, new UTF8Encoding(false));
            }
            Process.Start("notepad.exe", "\"" + path + "\"");
        }
        catch (Exception exception)
        {
            ShowError("マクロ定義ファイルを開けませんでした。\n" + exception.Message);
        }
    }

    private static bool TryLoadMacros(out LatexMacros macros)
    {
        macros = LatexMacros.Empty;
        var path = MacroPath;
        var definitions = "";
        try
        {
            definitions = File.ReadAllText(path, Encoding.UTF8);
            macros = LatexMacros.Parse(definitions);
            return true;
        }
        catch (FileNotFoundException) { return true; }
        catch (DirectoryNotFoundException) { return true; }
        catch (LatexConversionException exception)
        {
            var line = 1 + definitions.Take(exception.Position).Count(c => c == '\n');
            ShowError($"マクロ定義ファイルの {line} 行目に誤りがあります。\n" + path + "\n" + ErrorContext(definitions, exception.Position));
        }
        catch (Exception exception) when (exception is IOException or UnauthorizedAccessException or System.Security.SecurityException)
        {
            ShowError("マクロ定義ファイルを読み込めませんでした。\n" + exception.Message + "\n" + path);
        }
        return false;
    }

    internal static void Convert(Word.Application application)
    {
        var context = "";
        InsertionState insertion = null;
        try
        {
            if (!TryLoadMacros(out var macros)) return;
            var range = application.Selection.Range.Duplicate;
            if (!IsPlainText(range))
            {
                ShowError("文字列のみを選択してください。");
                return;
            }
            var paragraph = ReadEquation(range, macros, ref context);
            var package = FlatOpcPackage.Create(paragraph);
            insertion = new InsertionState(range);
            insertion.Insert(application, range, package);
            UpdateEquationNumbers(insertion.Document, paragraph);
            insertion.EndRecord(application);
        }
        catch (LatexConversionException exception)
        {
            ShowError(Describe(exception, context));
        }
        catch (Exception exception)
        {
            ReportInsertionFailure(application, insertion, exception);
        }
        finally
        {
            CloseRecord(application, insertion);
        }
    }

    private static XElement ReadEquation(Word.Range range, LatexMacros macros, ref string context)
    {
        context = range.Text.Replace('\r', '\n').Replace('\v', '\n').Replace('\t', ' ');
        var input = LatexInputReader.Read(context, CoversWholeParagraphs(range));
        context = input.Body;
        return OmmlConverter.Convert(input, macros);
    }

    private static void UpdateEquationNumbers(Word.Document document, XElement paragraph)
    {
        XNamespace w = "http://schemas.openxmlformats.org/wordprocessingml/2006/main";
        if (!paragraph.Descendants(w + "instrText").Any()) return;
        foreach (Word.Field field in document.StoryRanges[Word.WdStoryType.wdMainTextStory].Fields)
        {
            if (field.Type == Word.WdFieldType.wdFieldSequence
                && Regex.IsMatch(field.Code.Text, @"^\s*SEQ\s+Equation(?=\s|$)", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant))
            {
                field.Update();
            }
        }
    }

    private static void ReportInsertionFailure(Word.Application application, InsertionState insertion, Exception exception)
    {
        var message = "変換中に予期しないエラーが発生しました。\n" + exception.Message;
        try
        {
            insertion?.Rollback(application);
        }
        catch (Exception rollbackException)
        {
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
            ShowError("変換中に予期しないエラーが発生しました。\n" + exception.Message);
        }
    }

    private sealed class InsertionState
    {
        private readonly int start;
        private readonly int end;
        private readonly string selectedText;
        private readonly Word.Range story;
        private readonly int storyEnd;
        private readonly object style;
        private readonly Word.ParagraphFormat format;
        private readonly int paragraphCount;
        private bool recordOpen;
        private bool insertionAttempted;

        internal Word.Document Document { get; }

        internal InsertionState(Word.Range range)
        {
            this.Document = range.Document;
            this.start = range.Start;
            this.end = range.End;
            this.selectedText = range.Text;
            this.story = this.Document.StoryRanges[Word.WdStoryType.wdMainTextStory];
            this.storyEnd = this.story.End;
            var first = range.Paragraphs[1];
            this.style = first.get_Style();
            this.format = first.Format.Duplicate;
            this.paragraphCount = this.Document.Paragraphs.Count;
        }

        internal void Insert(Word.Application application, Word.Range range, string package)
        {
            application.UndoRecord.StartCustomRecord("LaTeX → 数式");
            this.recordOpen = true;
            this.insertionAttempted = true;
            range.InsertXML(package);
            RestoreParagraph();
        }

        private void RestoreParagraph()
        {
            if (this.Document.Paragraphs.Count > this.paragraphCount)
            {
                var mark = this.Document.Range(this.start, this.start).Paragraphs[1].Range.End - 1;
                this.Document.Range(mark, mark + 1).Delete();
            }
            var restored = this.Document.Range(this.start, this.start).Paragraphs[1];
            restored.set_Style(this.style);
            restored.Format = this.format;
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
            if (!this.insertionAttempted || !HasChanges()) return;
            object count = 1;
            this.Document.Undo(ref count);
            this.Document.Range(this.start, this.end).Select();
        }

        private bool HasChanges() => this.story.End != this.storyEnd
            || this.Document.Range(this.start, this.end).Text != this.selectedText;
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
        // selected. Inspect its enclosing paragraphs as well, using range intersection.
        var paragraphs = range.Duplicate;
        paragraphs.Expand(Word.WdUnits.wdParagraph);
        foreach (Word.Field field in paragraphs.Fields)
            if (field.Code.Start - 1 < range.End && field.Result.End + 1 > range.Start) return false;
        foreach (Word.Table table in paragraphs.Tables)
            if (table.Range.Start < range.End && table.Range.End > range.Start) return false;
        foreach (Word.OMath math in paragraphs.OMaths)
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
            LatexErrorKind.MacroExpansionLimit => "マクロの展開が終わりません（自分自身を呼び出していませんか）。",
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
        return message + "\n" + ErrorContext(source, exception.Position);
    }

    private static string ErrorContext(string source, int errorPosition)
    {
        var position = Math.Max(0, Math.Min(errorPosition, source.Length));
        var start = Math.Max(0, position - 20);
        return source.Substring(start, position - start) + "⟨ここ⟩"
            + source.Substring(position, Math.Min(20, source.Length - position));
    }

    private static void ShowError(string message) => MessageBox.Show(message, "CorrectEqn", MessageBoxButtons.OK, MessageBoxIcon.Error);
}
