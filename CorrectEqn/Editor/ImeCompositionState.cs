#nullable enable
using System;

namespace CorrectEqn.Editor;

internal sealed class ImeCompositionState
{
    private const int WM_IME_STARTCOMPOSITION = 0x010D;
    private const int WM_IME_ENDCOMPOSITION = 0x010E;

    private readonly Func<bool> query;
    private bool immComposing;
    private int wndProcDepth;
    private bool composingAtEntry;

    internal ImeCompositionState(Func<bool> query)
    {
        this.query = query;
    }

    internal bool IsComposing =>
        this.immComposing || (this.wndProcDepth > 0 && this.composingAtEntry) || this.query();

    internal void Enter(int message)
    {
        // SendMessage itself reenters WndProc.
        this.wndProcDepth++;
        // Word can briefly report no composition while handling a key.
        if (this.wndProcDepth == 1)
            this.composingAtEntry = this.query();

        if (message == WM_IME_STARTCOMPOSITION) this.immComposing = true;
    }

    internal void Handled(int message)
    {
        if (message == WM_IME_ENDCOMPOSITION) this.immComposing = false;
    }

    internal void Exit()
    {
        this.wndProcDepth--;
        if (this.wndProcDepth == 0) this.composingAtEntry = false;
    }
}
