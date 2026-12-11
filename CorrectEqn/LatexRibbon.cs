using System;
using System.Runtime.InteropServices;
using Office = Microsoft.Office.Core;

namespace CorrectEqn;

// Office calls these members with fixed signatures, so their parameters cannot be removed.
#pragma warning disable IDE0060
[ComVisible(true)]
public sealed class LatexRibbon : Office.IRibbonExtensibility
{
    private readonly Action convert;
    private readonly Action editMacros;
    private readonly Action showLabels;

    internal LatexRibbon(Action convert, Action editMacros, Action showLabels)
    {
        this.convert = convert;
        this.editMacros = editMacros;
        this.showLabels = showLabels;
    }

    public string GetCustomUI(string ribbonID) => $"""
        <customUI xmlns="http://schemas.microsoft.com/office/2009/07/customui">
          <ribbon><tabs><tab idMso="TabInsert">
            <group id="LatexGroup" label="LaTeX" insertAfterMso="GroupInsertSymbols">
              <button id="ConvertLatex" label="{UiStrings.Current.ConvertLabel}" size="large" imageMso="EquationInsertNew"
                screentip="{UiStrings.Current.ConvertScreenTip}" onAction="ConvertSelection" />
              <button id="EditMacros" label="{UiStrings.Current.MacrosLabel}" size="normal"
                screentip="{UiStrings.Current.MacrosScreenTip}" onAction="EditMacros" />
              <button id="ShowLabels" label="{UiStrings.Current.LabelsLabel}" size="normal" imageMso="CrossReferenceInsert"
                screentip="{UiStrings.Current.LabelsScreenTip}" onAction="ShowLabels" />
            </group>
          </tab></tabs></ribbon>
        </customUI>
        """;

    public void ConvertSelection(Office.IRibbonControl control) => this.convert();
    public void EditMacros(Office.IRibbonControl control) => this.editMacros();
    public void ShowLabels(Office.IRibbonControl control) => this.showLabels();
}
#pragma warning restore IDE0060
