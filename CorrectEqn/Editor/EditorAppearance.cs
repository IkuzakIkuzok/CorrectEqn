#nullable enable
using CorrectEqn.Core.Editor;
using CorrectEqn.Diagnostics;
using CorrectEqn.UI;
using System;
using System.Collections.Generic;
using System.Drawing;
using System.IO;
using System.Runtime.InteropServices;
using System.Windows.Forms;

namespace CorrectEqn.Editor;

internal sealed class EditorAppearance
{
    private const string DefaultFamily = "Consolas";
    private const int DefaultErrorUnderline = 6;
    private const int DefaultApproximationUnderline = 2;
    private const byte DEFAULT_CHARSET = 1;
    private readonly int errorUnderline;
    private readonly int approximationUnderline;

    internal static EditorAppearance Default { get; } = From(EditorAppearanceSettings.Empty);
    internal static string FilePath { get; } = Path.Combine(
        Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "CorrectEqn", "editor.json");

    internal string FontFamily { get; }
    internal float FontSize { get; }
    internal byte CharSet { get; }
    internal Color? Background { get; }
    internal Color? Foreground { get; }
    internal Color BracketBackground { get; }
    internal Color CommandForeground { get; }
    internal Color EnvironmentForeground { get; }
    internal Color SyntaxForeground { get; }
    internal Color CommentForeground { get; }
    internal int ErrorUnderline => SystemInformation.HighContrast ? DefaultErrorUnderline : this.errorUnderline;
    internal int ApproximationUnderline => SystemInformation.HighContrast ? DefaultApproximationUnderline : this.approximationUnderline;
    internal bool Unreadable { get; }
    internal IReadOnlyList<string> IgnoredItems { get; }
    internal string? Notice => this.Unreadable ? UiStrings.Current.EditorAppearanceUnreadable
        : this.IgnoredItems.Count == 0 ? null
        : string.Format(UiStrings.Current.EditorAppearanceIgnored, string.Join(", ", this.IgnoredItems));

    internal static EditorAppearance Load() => Load(FilePath);

    internal static EditorAppearance Load(string path)
    {
        try
        {
            var appearance = From(EditorAppearanceSettings.Parse(File.ReadAllText(path)));
            if (appearance.Unreadable) DebugLog.Write(() => "editor.json could not be parsed.");
            if (appearance.IgnoredItems.Count > 0)
                DebugLog.Write(() => $"editor.json: unknown or invalid items: {string.Join(", ", appearance.IgnoredItems)}");
            return appearance;
        }
        catch (FileNotFoundException) { return Default; }
        catch (DirectoryNotFoundException) { return Default; }
        catch (Exception exception)
        {
            DebugLog.Exception(exception);
            return new EditorAppearance(EditorAppearanceSettings.Empty, unreadable: true);
        }
    }

    internal static EditorAppearance From(EditorAppearanceSettings settings) => new(settings, settings.Unreadable);

    private EditorAppearance(EditorAppearanceSettings settings, bool unreadable)
    {
        this.Unreadable = unreadable;
        this.IgnoredItems = settings.IgnoredItems;
        this.FontFamily = DefaultFamily;
        if (settings.FontFamily is { } name)
        {
            if (RegularFamilyName(name) is { } family)
            {
                this.FontFamily = family;
                this.CharSet = EastAsianCharSet(family);
            }
            else
            {
                var ignored = new List<string>(settings.IgnoredItems) { "fontFamily" };
                ignored.Sort(StringComparer.Ordinal);
                this.IgnoredItems = ignored.AsReadOnly();
            }
        }
        this.FontSize = (float)(settings.FontSize ?? 11);
        this.Background = ToColor(settings.Background);
        this.Foreground = ToColor(settings.Foreground);
        this.BracketBackground = ToColor(settings.BracketBackground) ?? Color.FromArgb(0xFF, 0xE3, 0x8C);
        this.CommandForeground = ToColor(settings.CommandForeground) ?? Color.FromArgb(0x00, 0x00, 0xFF);
        this.EnvironmentForeground = ToColor(settings.EnvironmentForeground) ?? Color.FromArgb(0x26, 0x7F, 0x99);
        this.SyntaxForeground = ToColor(settings.SyntaxForeground) ?? Color.FromArgb(0xAF, 0x00, 0xDB);
        this.CommentForeground = ToColor(settings.CommentForeground) ?? Color.FromArgb(0x00, 0x80, 0x00);
        this.errorUnderline = settings.ErrorUnderline ?? DefaultErrorUnderline;
        this.approximationUnderline = settings.ApproximationUnderline ?? DefaultApproximationUnderline;
    }

    internal Font CreateFont() => new(this.FontFamily, this.FontSize, FontStyle.Regular, GraphicsUnit.Point, this.CharSet);

    private static Color? ToColor(int? rgb) => rgb is { } value ? Color.FromArgb(value | unchecked((int)0xFF000000)) : null;

    private static string? RegularFamilyName(string name)
    {
        try
        {
            using var family = new FontFamily(name);
            return family.IsStyleAvailable(FontStyle.Regular) ? family.Name : null;
        }
        catch (Exception exception)
        {
            DebugLog.Exception(exception);
            return null;
        }
    }

    private static byte EastAsianCharSet(string family)
    {
        try
        {
            var dc = GetDC(IntPtr.Zero);
            if (dc == IntPtr.Zero) return 0;
            try
            {
                var query = new LogFont { CharSet = DEFAULT_CHARSET, FaceName = family };
                byte result = 0;
                EnumFontFamiliesEx(dc, ref query, Collect, IntPtr.Zero, 0);
                return result;

                int Collect(ref LogFont font, IntPtr metric, int type, IntPtr data)
                {
                    // Prefer Japanese, Korean, Simplified Chinese, then Traditional Chinese.
                    var charset = font.CharSet;
                    if (charset is 128 or 129 or 134 or 136 && (result == 0 || charset < result))
                        result = charset;
                    return 1;
                }
            }
            finally
            {
                ReleaseDC(IntPtr.Zero, dc);
            }
        }
        catch (Exception exception)
        {
            DebugLog.Exception(exception);
            return 0;
        }
    }

    [StructLayout(LayoutKind.Sequential, CharSet = System.Runtime.InteropServices.CharSet.Unicode)]
    private struct LogFont
    {
        public int Height, Width, Escapement, Orientation, Weight;
        public byte Italic, Underline, StrikeOut, CharSet, OutPrecision, ClipPrecision, Quality, PitchAndFamily;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)]
        public string FaceName;
    }

    private delegate int EnumFontProc([In] ref LogFont font, IntPtr metric, int type, IntPtr data);

    [DllImport("gdi32.dll", CharSet = System.Runtime.InteropServices.CharSet.Unicode)]
    private static extern int EnumFontFamiliesEx(IntPtr dc, ref LogFont query, EnumFontProc callback, IntPtr data, int flags);

    [DllImport("user32.dll")]
    private static extern IntPtr GetDC(IntPtr window);

    [DllImport("user32.dll")]
    private static extern int ReleaseDC(IntPtr window, IntPtr dc);
}
