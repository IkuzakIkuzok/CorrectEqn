using CorrectEqn.Commands;
using System;
using System.Runtime.InteropServices;
using Office = Microsoft.Office.Core;

namespace CorrectEqn.UI;

// Office calls these members with fixed signatures, so their parameters cannot be removed.
#pragma warning disable IDE0060
[ComVisible(true)]
public sealed class LatexRibbon : Office.IRibbonExtensibility
{
    private readonly Action convert;
    private readonly Action paste;
    private readonly Action openEditor;
    private readonly Action editMacros;
    private readonly Action showLabels;

    private readonly UpdateCommand updates;

    internal LatexRibbon(Action convert, Action paste, Action openEditor, Action editMacros, Action showLabels, UpdateCommand updates)
    {
        this.convert = convert;
        this.paste = paste;
        this.openEditor = openEditor;
        this.editMacros = editMacros;
        this.showLabels = showLabels;
        this.updates = updates;
    }

    public string GetCustomUI(string ribbonID) => $"""
        <customUI xmlns="http://schemas.microsoft.com/office/2009/07/customui" onLoad="OnRibbonLoad">
          <ribbon><tabs><tab idMso="TabInsert">
            <group id="LatexGroup" label="LaTeX" insertAfterMso="GroupInsertSymbols">
              <button id="ConvertLatex" label="{UiStrings.Current.ConvertLabel}" size="large" imageMso="EquationInsertNew"
                screentip="{UiStrings.Current.ConvertScreenTip}" onAction="ConvertSelection" />
              <button id="PasteLatex" label="{UiStrings.Current.PasteLabel}" size="large" imageMso="Paste"
                screentip="{UiStrings.Current.PasteScreenTip}" onAction="PasteLatex" />
              <button id="LatexEditor" label="{UiStrings.Current.EditorLabel}" size="large" imageMso="TextBoxInsert"
                screentip="{UiStrings.Current.EditorScreenTip}" onAction="OpenLatexEditor" />
              <button id="EditMacros" label="{UiStrings.Current.MacrosLabel}" size="normal"
                screentip="{UiStrings.Current.MacrosScreenTip}" onAction="EditMacros" />
              <button id="ShowLabels" label="{UiStrings.Current.LabelsLabel}" size="normal" imageMso="CrossReferenceInsert"
                screentip="{UiStrings.Current.LabelsScreenTip}" onAction="ShowLabels" />
              <button id="OpenHelp" label="{UiStrings.Current.HelpLabel}" size="normal" imageMso="Help"
                screentip="{UiStrings.Current.HelpScreenTip}" onAction="OpenHelp" />
              <button id="CheckUpdates" getLabel="GetUpdateLabel" size="normal" getScreentip="GetUpdateScreenTip"
                onAction="CheckUpdates" />
              <checkBox id="CheckUpdatesAtStartup" label="{UiStrings.Current.UpdateAtStartupLabel}" screentip="{UiStrings.Current.UpdateAtStartupScreenTip}"
                getPressed="GetCheckAtStartup" onAction="SetCheckAtStartup" />
            </group>
          </tab></tabs></ribbon>
        </customUI>
        """;

    public void OnRibbonLoad(Office.IRibbonUI ribbon) => this.updates.OnRibbonLoad(ribbon);
    public void CheckUpdates(Office.IRibbonControl control) => this.updates.Check();
    public string GetUpdateLabel(Office.IRibbonControl control) => this.updates.GetLabel();
    public string GetUpdateScreenTip(Office.IRibbonControl control) => this.updates.GetScreenTip();
    public bool GetCheckAtStartup(Office.IRibbonControl control) => this.updates.GetCheckAtStartup();
    public void SetCheckAtStartup(Office.IRibbonControl control, bool pressed) => this.updates.SetCheckAtStartup(pressed);

    public void ConvertSelection(Office.IRibbonControl control) => this.convert();
    public void PasteLatex(Office.IRibbonControl control) => this.paste();
    public void OpenLatexEditor(Office.IRibbonControl control) => this.openEditor();
    public void EditMacros(Office.IRibbonControl control) => this.editMacros();
    public void ShowLabels(Office.IRibbonControl control) => this.showLabels();
    public void OpenHelp(Office.IRibbonControl control) => HelpCommand.Open();
}
#pragma warning restore IDE0060
