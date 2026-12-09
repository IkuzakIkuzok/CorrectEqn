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

    internal LatexRibbon(Action convert) => this.convert = convert;

    public string GetCustomUI(string ribbonID) => """
        <customUI xmlns="http://schemas.microsoft.com/office/2009/07/customui">
          <ribbon><tabs><tab idMso="TabInsert">
            <group id="LatexGroup" label="LaTeX" insertAfterMso="GroupInsertSymbols">
              <button id="ConvertLatex" label="LaTeX → 数式" size="large" imageMso="EquationInsertNew"
                screentip="選択した LaTeX を Word の数式に変換します" onAction="ConvertSelection" />
            </group>
          </tab></tabs></ribbon>
        </customUI>
        """;

    public void ConvertSelection(Office.IRibbonControl control) => this.convert();
}
#pragma warning restore IDE0060
