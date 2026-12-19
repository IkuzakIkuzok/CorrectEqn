using CorrectEqn.Conversion;
using CorrectEqn.Core;
using CorrectEqn.Core.Latex;
using CorrectEqn.Diagnostics;
using CorrectEqn.UI;
using System;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Text;

namespace CorrectEqn.Commands;

// The per-user macro definition file (spec 20261209-user-macros).
internal static class MacroFile
{
    private static string FilePath => Path.Combine(
        Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "CorrectEqn", "macros.tex");

    // Opens the file in Notepad, creating it from the template first if it does not exist.
    internal static void Edit()
    {
        try
        {
            var path = FilePath;
            Directory.CreateDirectory(Path.GetDirectoryName(path));
            if (!File.Exists(path)) File.WriteAllText(path, UiStrings.Current.MacroTemplate, new UTF8Encoding(false));
            Process.Start("notepad.exe", "\"" + path + "\"");
        }
        catch (Exception exception)
        {
            DebugLog.Exception(exception);
            Messages.ShowError(UiStrings.Current.MacroCannotOpen + "\n" + exception.Message);
        }
    }

    // Reads the definitions; a missing file means no macros. Shows the error and returns false when the file cannot be used.
    internal static bool TryLoad(out LatexMacros macros) => TryLoad(out macros, showErrors: true);

    internal static bool TryLoadQuietly(out LatexMacros macros) => TryLoad(out macros, showErrors: false);

    private static bool TryLoad(out LatexMacros macros, bool showErrors)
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
            DebugLog.Exception(exception);
            return true;
        }
        catch (LatexConversionException exception)
        {
            DebugLog.Exception(exception);
            if (!showErrors) return false;
            var line = 1 + definitions.Take(exception.Position).Count(c => c == '\n');
            Messages.ShowError(string.Format(UiStrings.Current.MacroErrorAtLine, line) + "\n" + path + "\n"
                + LatexErrorText.ErrorContext(definitions, exception.Position));
        }
        catch (Exception exception) when (exception is IOException or UnauthorizedAccessException or System.Security.SecurityException)
        {
            DebugLog.Exception(exception);
            if (showErrors) Messages.ShowError(UiStrings.Current.MacroCannotRead + "\n" + exception.Message + "\n" + path);
        }
        return false;
    }
}
