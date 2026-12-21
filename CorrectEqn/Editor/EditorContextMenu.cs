#nullable enable
using CorrectEqn.Diagnostics;
using CorrectEqn.UI;
using System;
using System.Runtime.InteropServices;
using System.Windows.Forms;

namespace CorrectEqn.Editor;

internal static class EditorContextMenu
{
    internal static ContextMenuStrip Create(LatexTextBox box, UiStrings strings)
    {
        var menu = new ContextMenuStrip();
        ToolStripItem AddEdit(string label, Action edit) => menu.Items.Add(label, null, (_, _) =>
        {
            if (!box.ReadOnly) edit();
        });

        var undo = AddEdit(strings.EditorMenuUndo, box.Undo);
        var redo = AddEdit(strings.EditorMenuRedo, box.Redo);
        menu.Items.Add(new ToolStripSeparator());
        var cut = menu.Items.Add(strings.EditorMenuCut, null, (_, _) => box.CutPlain());
        var copy = menu.Items.Add(strings.EditorMenuCopy, null, (_, _) => box.CopyPlain());
        var paste = AddEdit(strings.EditorMenuPaste, box.PasteFromClipboard);
        var delete = AddEdit(strings.EditorMenuDelete, () => box.SelectedText = "");
        menu.Items.Add(new ToolStripSeparator());
        menu.Items.Add(strings.EditorMenuSelectAll, null, (_, _) => box.SelectAll());
        menu.Opening += (_, e) =>
        {
            if (box.IsComposing)
            {
                e.Cancel = true;
                return;
            }
            undo.Enabled = box.CanUndo;
            redo.Enabled = box.CanRedo;
            cut.Enabled = copy.Enabled = delete.Enabled = box.SelectionLength > 0;
            try
            {
                paste.Enabled = Clipboard.ContainsText();
            }
            catch (ExternalException exception)
            {
                DebugLog.Exception(exception);
                paste.Enabled = false;
            }
        };
        return menu;
    }
}
