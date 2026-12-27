using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Runtime.Serialization.Json;
using System.Text;

namespace CorrectEqn.Core.Editor;

public sealed class EditorAppearanceSettings
{
    public static EditorAppearanceSettings Empty { get; } = new([]);
    public string? FontFamily { get; }
    public double? FontSize { get; }
    public int? Background { get; }
    public int? Foreground { get; }
    public int? BracketBackground { get; }
    public int? CommandForeground { get; }
    public int? EnvironmentForeground { get; }
    public int? SyntaxForeground { get; }
    public int? CommentForeground { get; }
    public int? ErrorUnderline { get; }
    public int? ApproximationUnderline { get; }
    public bool Unreadable { get; }
    public IReadOnlyList<string> IgnoredItems { get; }

    public static EditorAppearanceSettings Parse(string text)
    {
        ArgumentNullException.ThrowIfNull(text);
        if (text.Length > 0 && text[0] == '\uFEFF') text = text.Substring(1);
        try
        {
            var serializer = new DataContractJsonSerializer(typeof(Dictionary<string, object?>),
                new DataContractJsonSerializerSettings { UseSimpleDictionaryFormat = true });
            using var stream = new MemoryStream(Encoding.UTF8.GetBytes(text));
            return new EditorAppearanceSettings((Dictionary<string, object?>?)serializer.ReadObject(stream));
        }
        catch (Exception)
        {
            return new EditorAppearanceSettings(null);
        }
    }

    private EditorAppearanceSettings(Dictionary<string, object?>? items)
    {
        if (items is null)
        {
            this.Unreadable = true;
            this.IgnoredItems = [];
            return;
        }

        var ignored = new List<string>();
        foreach (var item in items)
        {
            if (item.Value is null) continue;
            switch (item.Key)
            {
                case "fontFamily" when item.Value is string name && !string.IsNullOrWhiteSpace(name):
                    this.FontFamily = name.Trim();
                    break;
                case "fontSize" when ReadSize(item.Value) is { } size:
                    this.FontSize = size;
                    break;
                case "background" when ReadColor(item.Value) is { } background:
                    this.Background = background;
                    break;
                case "foreground" when ReadColor(item.Value) is { } foreground:
                    this.Foreground = foreground;
                    break;
                case "bracketBackground" when ReadColor(item.Value) is { } bracketBackground:
                    this.BracketBackground = bracketBackground;
                    break;
                case "commandForeground" when ReadColor(item.Value) is { } command:
                    this.CommandForeground = command;
                    break;
                case "environmentForeground" when ReadColor(item.Value) is { } environment:
                    this.EnvironmentForeground = environment;
                    break;
                case "syntaxForeground" when ReadColor(item.Value) is { } syntax:
                    this.SyntaxForeground = syntax;
                    break;
                case "commentForeground" when ReadColor(item.Value) is { } comment:
                    this.CommentForeground = comment;
                    break;
                case "errorUnderline" when ReadUnderline(item.Value) is { } error:
                    this.ErrorUnderline = error;
                    break;
                case "approximationUnderline" when ReadUnderline(item.Value) is { } approximation:
                    this.ApproximationUnderline = approximation;
                    break;
                default:
                    ignored.Add(item.Key);
                    break;
            }
        }
        ignored.Sort(StringComparer.Ordinal);
        this.IgnoredItems = ignored.AsReadOnly();
    }

    private static double? ReadSize(object value) => value switch
    {
        int size and >= 6 and <= 72 => size,
        long size and >= 6 and <= 72 => size,
        decimal size and >= 6 and <= 72 => (double)size,
        double size and >= 6 and <= 72 => size,
        _ => null,
    };

    private static int? ReadUnderline(object value) => value switch
    {
        "black" => 1,
        "blue" => 2,
        "aqua" or "cyan" => 3,
        "lime" => 4,
        "fuchsia" or "magenta" => 5,
        "red" => 6,
        "yellow" => 7,
        "white" => 8,
        "navy" => 9,
        "teal" => 10,
        "green" => 11,
        "purple" => 12,
        "maroon" => 13,
        "olive" => 14,
        "gray" => 15,
        _ => null,
    };

    private static int? ReadColor(object value)
    {
        if (value is not string { Length: 7 } text || text[0] != '#') return null;
        var digits = text.Substring(1);
        return digits.All(Uri.IsHexDigit) ? int.Parse(digits, NumberStyles.HexNumber, CultureInfo.InvariantCulture) : null;
    }
}
