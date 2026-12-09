using CorrectEqn.Core;
using System;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Text;

namespace CorrectEqn;

// The per-user macro definition file (spec 20261209-user-macros).
internal static class MacroFile
{
    private static string FilePath => Path.Combine(
        Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "CorrectEqn", "macros.tex");

    private const string Template = """
        % CorrectEqn のマクロ定義ファイルです。
        % \newcommand・\renewcommand・\DeclareMathOperator で定義できます。
        % 保存すると、次の変換から使われます。
        % 例:
        % \newcommand{\R}{\mathbb{R}}
        % \newcommand{\abs}[1]{\left|#1\right|}
        % \DeclareMathOperator{\tr}{tr}

        """;

    // Opens the file in Notepad, creating it from the template first if it does not exist.
    internal static void Edit()
    {
        try
        {
            var path = FilePath;
            Directory.CreateDirectory(Path.GetDirectoryName(path));
            if (!File.Exists(path)) File.WriteAllText(path, Template, new UTF8Encoding(false));
            Process.Start("notepad.exe", "\"" + path + "\"");
        }
        catch (Exception exception)
        {
            LatexSelectionConverter.ShowError("マクロ定義ファイルを開けませんでした。\n" + exception.Message);
        }
    }

    // Reads the definitions; a missing file means no macros. Shows the error and returns false when the file cannot be used.
    internal static bool TryLoad(out LatexMacros macros)
    {
        macros = LatexMacros.Empty;
        var path = FilePath;
        var definitions = "";
        try
        {
            definitions = File.ReadAllText(path, Encoding.UTF8);
            macros = LatexMacros.Parse(definitions);
            return true;
        }
        catch (Exception exception) when (exception is FileNotFoundException or DirectoryNotFoundException)
        {
            return true;
        }
        catch (LatexConversionException exception)
        {
            var line = 1 + definitions.Take(exception.Position).Count(c => c == '\n');
            LatexSelectionConverter.ShowError($"マクロ定義ファイルの {line} 行目に誤りがあります。\n" + path + "\n"
                + LatexSelectionConverter.ErrorContext(definitions, exception.Position));
        }
        catch (Exception exception) when (exception is IOException or UnauthorizedAccessException or System.Security.SecurityException)
        {
            LatexSelectionConverter.ShowError("マクロ定義ファイルを読み込めませんでした。\n" + exception.Message + "\n" + path);
        }
        return false;
    }
}
