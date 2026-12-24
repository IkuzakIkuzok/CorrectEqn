using CorrectEqn.Commands;
using CorrectEqn.Conversion;
using CorrectEqn.Diagnostics;
using CorrectEqn.Editor;
using CorrectEqn.Numbering;
using CorrectEqn.UI;
using Microsoft.Office.Tools.Word;
using System;
using System.Collections.Generic;
using System.Linq;
using System.Text;
using System.Xml.Linq;
using Office = Microsoft.Office.Core;
using Word = Microsoft.Office.Interop.Word;

namespace CorrectEqn;

public partial class ThisAddIn
{
    private readonly UpdateCommand updates = new();

#if TEST_AUTOMATION
    protected override object RequestComAddInAutomationService() => new TestAutomation(this.Application);
#endif

    protected override Office.IRibbonExtensibility CreateRibbonExtensibilityObject()
    {
        return new LatexRibbon(() => LatexSelectionConverter.Convert(this.Application),
            () => LatexSelectionConverter.PasteClipboard(this.Application),
            () => LatexEditorCommand.Show(this.Application), MacroFileCommand.Edit,
            () => EquationLabelView.Show(this.Application), this.updates);
    }

    private void ThisAddIn_Startup(object sender, System.EventArgs e)
    {
        this.Application.DocumentBeforeClose += OnDocumentBeforeClose;
        this.updates.StartAutomaticCheck();
    }

    private void OnDocumentBeforeClose(Word.Document document, ref bool _) => LastEditorInsertion.DocumentClosing(document);

    private void ThisAddIn_Shutdown(object sender, System.EventArgs e)
    {
        LastEditorInsertion.Forget();
        this.Application.DocumentBeforeClose -= OnDocumentBeforeClose;
        this.updates.Shutdown();
    }

    #region VSTO generated code

    /// <summary>
    /// Required method for Designer support - do not modify
    /// the contents of this method with the code editor.
    /// </summary>
    private void InternalStartup()
    {
        Startup += new System.EventHandler(ThisAddIn_Startup);
        Shutdown += new System.EventHandler(ThisAddIn_Shutdown);
    }

    #endregion
}
