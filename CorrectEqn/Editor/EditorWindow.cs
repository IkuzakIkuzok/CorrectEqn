#nullable enable
using CorrectEqn.Conversion;
using CorrectEqn.Core;
using CorrectEqn.Core.Editor;
using CorrectEqn.Diagnostics;
using CorrectEqn.UI;
using System;
using System.Drawing;
using System.Threading.Tasks;
using System.Windows.Forms;
using Word = Microsoft.Office.Interop.Word;

namespace CorrectEqn.Editor;

internal sealed class EditorWindow : Form
{
    private readonly Word.Application application;
    private readonly LatexTextBox input;
    private readonly EditorFindPanel findPanel;
    private readonly Label status;
    private readonly Timer checkTimer = new() { Interval = 300 };
    private readonly EditorConditions conditions;
    private readonly string? initialText;
    private string? openingNotice;
    private int revision;
    private (int Revision, int Position)? displayedError;
    private bool checking;
    private volatile bool closed;

    internal EditorWindow(Word.Application application, EditorAppearance appearance, EditorConditions conditions, string? initialText)
        : this(application, appearance, conditions, initialText, false)
    {
    }

    internal EditorWindow(Word.Application application, EditorAppearance appearance, EditorConditions conditions, string? initialText,
        bool restored)
    {
        this.application = application;
        this.conditions = conditions;
        this.initialText = initialText;
        this.Text = initialText is null ? UiStrings.Current.EditorWindowTitle : UiStrings.Current.EditorEditTitle;
        this.Icon = AppIcon.Icon;
        this.Font = SystemFonts.MessageBoxFont;
        this.AutoScaleMode = AutoScaleMode.Font;
        this.StartPosition = FormStartPosition.CenterParent;
        this.ShowInTaskbar = false;
        this.MinimizeBox = false;
        this.MaximizeBox = false;
        this.FormBorderStyle = FormBorderStyle.Sizable;
        this.ClientSize = new Size(560, 260);
        this.Padding = new Padding(8);

        this.input = new LatexTextBox(appearance) { Dock = DockStyle.Fill, TabIndex = 0 };
        var completion = new EditorCompletionList(this.input);
        this.input.Completion = completion;
        this.Controls.Add(completion);
        Resize += (_, _) => completion.Dismiss();
        Load += (_, _) => StartVocabulary(completion);
        this.findPanel = new EditorFindPanel(this.input, appearance, conditions, this.Font) { Dock = DockStyle.Top, TabIndex = 1 };
        this.status = new Label
        {
            Dock = DockStyle.Bottom,
            Height = this.Font.Height + 6,
            TextAlign = ContentAlignment.MiddleLeft,
            AutoEllipsis = true,
            UseMnemonic = false,
        };
        this.status.Click += (_, _) => TryJumpToError();
        this.input.TextChanged += (_, _) => ScheduleCheck();
        this.checkTimer.Tick += (_, _) => StartCheck();
        var insert = new Button
        {
            Text = initialText is null ? UiStrings.Current.EditorInsertButton : UiStrings.Current.EditorReplaceButton,
            AutoSize = true,
            TabIndex = 0,
        };
        insert.Click += (_, _) => Insert();
        var close = new Button
        {
            Text = UiStrings.Current.Close,
            AutoSize = true,
            DialogResult = DialogResult.Cancel,
            TabIndex = 1,
        };
        this.CancelButton = close;
        var buttons = new FlowLayoutPanel
        {
            Dock = DockStyle.Bottom,
            AutoSize = true,
            FlowDirection = FlowDirection.RightToLeft,
            WrapContents = false,
            TabIndex = 2,
        };
        buttons.Controls.Add(close);
        buttons.Controls.Add(insert);
        this.Controls.Add(this.input);
        this.Controls.Add(this.findPanel);
        this.Controls.Add(this.status);
        this.Controls.Add(buttons);
        var row = buttons.GetPreferredSize(Size.Empty);
        var minimum = SizeFromClientSize(new Size(row.Width + this.Padding.Horizontal,
            row.Height + this.status.Height + this.Padding.Vertical + 60));
        this.MinimumSize = minimum;
        Layout += (_, _) => this.MinimumSize = this.findPanel.IsOpen
            ? new Size(minimum.Width, minimum.Height + this.findPanel.Height) : minimum;
        if (initialText is not null)
        {
            this.input.Text = initialText;
            this.input.Select(this.input.TextLength, 0);
        }
        this.ActiveControl = this.input;
        this.openingNotice = appearance.Notice ?? (restored ? UiStrings.Current.EditorRestoredNotice : null);
        if (this.openingNotice is not null)
        {
            this.status.Text = this.openingNotice;
            this.input.TextChanged += DismissNotice;
        }
    }

    private void DismissNotice(object? sender, EventArgs e)
    {
        this.input.TextChanged -= DismissNotice;
        this.openingNotice = null;
        this.status.Text = "";
    }

    private void StartVocabulary(EditorCompletionList completion)
    {
        _ = Task.Run(() =>
        {
            try
            {
                var vocabulary = LatexVocabulary.Build(this.conditions.Macros);
                PostToWindow(() => completion.SetVocabulary(vocabulary));
            }
            catch (Exception exception)
            {
                DebugLog.Exception(exception);
            }
        });
    }

    private void ScheduleCheck()
    {
        if (this.closed) return;
        this.revision++;
        this.status.Cursor = Cursors.Default;
        this.checkTimer.Stop();
        this.checkTimer.Start();
    }

    private void StartCheck()
    {
        this.checkTimer.Stop();
        if (this.closed || this.checking) return;
        if (this.input.IsComposing)
        {
            // Word sends no notification when composition ends.
            this.checkTimer.Start();
            return;
        }
        var text = this.input.Text;
        if (string.IsNullOrWhiteSpace(text))
        {
            this.status.Text = this.openingNotice ?? "";
            return;
        }
        var version = this.revision;
        this.checking = true;
        _ = Task.Run(() =>
        {
            EquationReading? reading = null;
            Exception? failure = null;
            try
            {
                reading = EquationSource.Read(text, () => this.conditions.CoversWholeParagraphs, this.conditions.Macros);
                // Run the converter probes on this worker before the status line reads the result.
                _ = reading.Suggestions;
                _ = reading.Correction;
            }
            catch (Exception exception)
            {
                failure = exception;
            }
            PostToWindow(() => FinishCheck(version, text, reading, failure));
        });
    }

    private void PostToWindow(Action action)
    {
        if (this.closed) return;
        try
        {
            BeginInvoke(new Action(() =>
            {
                if (!this.closed) action();
            }));
        }
        catch (InvalidOperationException) when (this.closed)
        {
            // The window closed between the flag check and BeginInvoke.
        }
    }

    private void FinishCheck(int version, string text, EquationReading? reading, Exception? failure)
    {
        this.checking = false;
        if (failure is not null) DebugLog.Exception(failure);
        if (version != this.revision)
        {
            ScheduleCheck();
            return;
        }
        if (reading?.Error is null)
        {
            this.status.Text = this.openingNotice ?? "";
            return;
        }
        this.input.TextChanged -= DismissNotice;
        this.openingNotice = null;
        var (line, column) = EquationSource.LineAndColumn(text, reading.ErrorPosition);
        var format = reading.Kind switch
        {
            EquationReadingKind.Approximable => UiStrings.Current.EditorApproximationAt,
            EquationReadingKind.Error when reading.Correction is not null => UiStrings.Current.EditorCorrectionAt,
            _ => UiStrings.Current.EditorErrorAt,
        };
        this.displayedError = (version, reading.ErrorPosition);
        this.status.Text = string.Format(format, line, column,
            LatexErrorText.Message(reading.Error, LatexOrigin.Editor, reading.Suggestions));
        this.status.Cursor = Cursors.Hand;
        if (!this.input.IsComposing && LatexErrorMark.Find(text, reading.ErrorPosition) is { } mark)
            this.input.UnderlineError(mark.Start, mark.Length, reading.Kind == EquationReadingKind.Approximable);
    }

    private bool TryJumpToError()
    {
        if (this.input.IsComposing) return false;
        if (this.displayedError is not { } error || error.Revision != this.revision) return false;
        this.input.Select(error.Position, 0);
        this.input.ScrollToCaret();
        this.input.Focus();
        return true;
    }

    protected override void OnFormClosed(FormClosedEventArgs e)
    {
        this.closed = true;
        this.checkTimer.Stop();
        base.OnFormClosed(e);
    }

    protected override void Dispose(bool disposing)
    {
        this.closed = true;
        if (disposing) this.checkTimer.Dispose();
        base.Dispose(disposing);
    }

    protected override bool ProcessCmdKey(ref Message msg, Keys keyData)
    {
        if (this.findPanel.HandleKey(keyData, this.ActiveControl)) return true;
        if (keyData == Keys.F8 && TryJumpToError()) return true;
        if (keyData != (Keys.Control | Keys.Enter)) return base.ProcessCmdKey(ref msg, keyData);
        Insert();
        return true;
    }

    protected override void OnFormClosing(FormClosingEventArgs e)
    {
        base.OnFormClosing(e);
        if (e.Cancel || !AsksBeforeClosing(e.CloseReason)) return;
        try
        {
            if (Messages.Ask(this, UiStrings.Current.EditorDiscardQuestion)) return;
        }
        catch (Exception exception)
        {
            DebugLog.Exception(exception);
            Messages.Show(this, Messages.Unexpected(exception), Messages.Caption, MessageBoxIcon.Error);
        }
        e.Cancel = true;
        this.input.Focus();
    }

    // A successful insertion and the end of the session close without asking; any other close would lose the text.
    private bool AsksBeforeClosing(CloseReason reason) =>
        this.DialogResult != DialogResult.OK &&
        reason is not (CloseReason.WindowsShutDown or CloseReason.TaskManagerClosing) &&
        (this.initialText is null ? !string.IsNullOrWhiteSpace(this.input.Text) : this.input.Text != this.initialText);

    private void Insert()
    {
        try
        {
            var text = this.input.Text;
            if (string.IsNullOrWhiteSpace(text))
            {
                DebugLog.Write(() => "Editor: empty text");
                var message = this.initialText is null ? UiStrings.Current.EditorEmpty : UiStrings.Current.EditorEmptyReplacement;
                Messages.Show(this, message, Messages.Caption, MessageBoxIcon.Error);
            }
            else if (LatexSelectionConverter.InsertFromEditor(this.application, text, this.initialText is not null, this.conditions))
            {
                this.DialogResult = DialogResult.OK;
                return;
            }
            this.input.Focus();
        }
        catch (Exception exception)
        {
            DebugLog.Exception(exception);
            Messages.Show(this, Messages.Unexpected(exception), Messages.Caption, MessageBoxIcon.Error);
        }
    }
}
