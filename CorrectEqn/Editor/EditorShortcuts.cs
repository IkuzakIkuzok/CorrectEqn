#nullable enable
using System.Windows.Forms;

namespace CorrectEqn.Editor;

internal static class EditorShortcuts
{
    internal static bool IsBlocked(Keys keyData)
    {
        // AltGr sends Ctrl+Alt on layouts that use it to type characters.
        if ((keyData & (Keys.Control | Keys.Alt)) != Keys.Control) return false;
        var key = keyData & Keys.KeyCode;
        if (key == Keys.Z || ((keyData & Keys.Shift) == 0 && key is Keys.A or Keys.C or Keys.X or Keys.V or Keys.Y))
            return false;
        return key is >= Keys.A and <= Keys.Z or >= Keys.D0 and <= Keys.D9 or >= Keys.NumPad0 and <= Keys.Divide
            or >= Keys.OemSemicolon and <= Keys.Oemtilde or >= Keys.OemOpenBrackets and <= Keys.OemBackslash;
    }
}
