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

    internal LatexRibbon(Action convert, Action editMacros)
    {
        this.convert = convert;
        this.editMacros = editMacros;
    }

    public string GetCustomUI(string ribbonID) => $"""
        <customUI xmlns="http://schemas.microsoft.com/office/2009/07/customui">
          <ribbon><tabs><tab idMso="TabInsert">
            <group id="LatexGroup" label="{UiStrings.Current.RibbonGroupLabel}" insertAfterMso="GroupInsertSymbols">
              <button id="ConvertLatex" label="{UiStrings.Current.ConvertLabel}" size="large" imageMso="EquationInsertNew"
                screentip="{UiStrings.Current.ConvertScreenTip}" onAction="ConvertSelection" />
              <button id="EditMacros" label="{UiStrings.Current.MacrosLabel}" size="normal"
                screentip="{UiStrings.Current.MacrosScreenTip}" onAction="EditMacros" />
            </group>
          </tab></tabs></ribbon>
        </customUI>
        """;

    public void ConvertSelection(Office.IRibbonControl control) => this.convert();
    public void EditMacros(Office.IRibbonControl control) => this.editMacros();
}
#pragma warning restore IDE0060
