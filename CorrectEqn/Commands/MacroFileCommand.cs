using CorrectEqn.Conversion;
using CorrectEqn.Diagnostics;
using CorrectEqn.UI;
using System;
using System.Diagnostics;
using System.IO;
using System.Text;

namespace CorrectEqn.Commands;

// Opens the macro file in Notepad (ribbon: Macros).
internal static class MacroFileCommand
{
    // Opens the file in Notepad, creating it from the template first if it does not exist.
    internal static void Edit()
    {
        try
        {
            var path = MacroFile.FilePath;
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
}
