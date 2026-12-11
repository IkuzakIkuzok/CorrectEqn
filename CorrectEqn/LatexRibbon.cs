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

    private readonly Action checkUpdates;
    private readonly Func<string> updateLabel;
    private readonly Func<string> updateScreenTip;
    private readonly Func<bool> getCheckAtStartup;
    private readonly Action<bool> setCheckAtStartup;
    private readonly Action<Office.IRibbonUI> onRibbonLoad;

    internal LatexRibbon(Action convert, Action editMacros, Action showLabels,
        Action checkUpdates, Func<string> updateLabel, Func<string> updateScreenTip,
        Func<bool> getCheckAtStartup, Action<bool> setCheckAtStartup, Action<Office.IRibbonUI> onRibbonLoad)
    {
        this.convert = convert;
        this.editMacros = editMacros;
        this.showLabels = showLabels;
        this.checkUpdates = checkUpdates;
        this.updateLabel = updateLabel;
        this.updateScreenTip = updateScreenTip;
        this.getCheckAtStartup = getCheckAtStartup;
        this.setCheckAtStartup = setCheckAtStartup;
        this.onRibbonLoad = onRibbonLoad;
    }

    public string GetCustomUI(string ribbonID) => $"""
        <customUI xmlns="http://schemas.microsoft.com/office/2009/07/customui" onLoad="OnRibbonLoad">
          <ribbon><tabs><tab idMso="TabInsert">
            <group id="LatexGroup" label="LaTeX" insertAfterMso="GroupInsertSymbols">
              <button id="ConvertLatex" label="{UiStrings.Current.ConvertLabel}" size="large" imageMso="EquationInsertNew"
                screentip="{UiStrings.Current.ConvertScreenTip}" onAction="ConvertSelection" />
              <button id="EditMacros" label="{UiStrings.Current.MacrosLabel}" size="normal"
                screentip="{UiStrings.Current.MacrosScreenTip}" onAction="EditMacros" />
              <button id="ShowLabels" label="{UiStrings.Current.LabelsLabel}" size="normal" imageMso="CrossReferenceInsert"
                screentip="{UiStrings.Current.LabelsScreenTip}" onAction="ShowLabels" />
              <button id="CheckUpdates" getLabel="GetUpdateLabel" size="normal" getScreentip="GetUpdateScreenTip"
                onAction="CheckUpdates" />
              <checkBox id="CheckUpdatesAtStartup" label="{UiStrings.Current.UpdateAtStartupLabel}" screentip="{UiStrings.Current.UpdateAtStartupScreenTip}"
                getPressed="GetCheckAtStartup" onAction="SetCheckAtStartup" />
            </group>
          </tab></tabs></ribbon>
        </customUI>
        """;

    public void OnRibbonLoad(Office.IRibbonUI ribbon) => this.onRibbonLoad(ribbon);
    public void CheckUpdates(Office.IRibbonControl control) => this.checkUpdates();
    public string GetUpdateLabel(Office.IRibbonControl control) => this.updateLabel();
    public string GetUpdateScreenTip(Office.IRibbonControl control) => this.updateScreenTip();
    public bool GetCheckAtStartup(Office.IRibbonControl control) => this.getCheckAtStartup();
    public void SetCheckAtStartup(Office.IRibbonControl control, bool pressed) => this.setCheckAtStartup(pressed);

    public void ConvertSelection(Office.IRibbonControl control) => this.convert();
    public void EditMacros(Office.IRibbonControl control) => this.editMacros();
    public void ShowLabels(Office.IRibbonControl control) => this.showLabels();
}
#pragma warning restore IDE0060
