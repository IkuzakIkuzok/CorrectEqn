using CorrectEqn.Core.Editor;
using System;
using Xunit;

namespace CorrectEqn.Core.Tests;

public sealed class EditorAppearanceSettingsTests
{
    private static void Check(EditorAppearanceSettings settings, string? family = null, double? size = null,
        int? background = null, int? foreground = null, int? bracketBackground = null, bool unreadable = false,
        params string[] ignored)
    {
        Assert.Equal(family, settings.FontFamily);
        Assert.Equal(size, settings.FontSize);
        Assert.Equal(background, settings.Background);
        Assert.Equal(foreground, settings.Foreground);
        Assert.Equal(bracketBackground, settings.BracketBackground);
        Assert.Equal(unreadable, settings.Unreadable);
        Assert.Equal(ignored, settings.IgnoredItems);
    }

    [Fact]
    public void ReadsAllItems()
    {
        const string text = """
            {"fontFamily": "BIZ UDGothic", "fontSize": 14, "background": "#1E1E1E", "foreground": "#D4D4D4", "bracketBackground": "#264F78"}
            """;
        Check(EditorAppearanceSettings.Parse(text), "BIZ UDGothic", 14, 0x1E1E1E, 0xD4D4D4, 0x264F78);
    }

    [Fact]
    public void ReadsHighlightColors()
    {
        var settings = EditorAppearanceSettings.Parse("""
            {"commandForeground": "#569CD6", "environmentForeground": "#4EC9B0",
             "syntaxForeground": "#C586C0", "commentForeground": "#6A9955"}
            """);
        Check(settings);
        Assert.Equal(0x569CD6, settings.CommandForeground);
        Assert.Equal(0x4EC9B0, settings.EnvironmentForeground);
        Assert.Equal(0xC586C0, settings.SyntaxForeground);
        Assert.Equal(0x6A9955, settings.CommentForeground);
    }

    [Fact]
    public void ReportsInvalidHighlightColorsInOrdinalOrder()
    {
        var settings = EditorAppearanceSettings.Parse("""
            {"commandForeground": "blue", "environmentForeground": "#FFF",
             "syntaxForeground": 1, "commentForeground": "#GGGGGG"}
            """);
        Check(settings, ignored: ["commandForeground", "commentForeground", "environmentForeground", "syntaxForeground"]);
        CheckUnsetHighlightColors(settings);
    }

    [Fact]
    public void OmitsNullHighlightColors()
    {
        var settings = EditorAppearanceSettings.Parse("""
            {"commandForeground": null, "environmentForeground": null, "syntaxForeground": null, "commentForeground": null}
            """);
        Check(settings);
        CheckUnsetHighlightColors(settings);
    }

    private static void CheckUnsetHighlightColors(EditorAppearanceSettings settings)
    {
        Assert.Null(settings.CommandForeground);
        Assert.Null(settings.EnvironmentForeground);
        Assert.Null(settings.SyntaxForeground);
        Assert.Null(settings.CommentForeground);
    }

    [Fact]
    public void EmptyHasNoItems() => Check(EditorAppearanceSettings.Empty);

    [Theory]
    [InlineData("black", 1)]
    [InlineData("blue", 2)]
    [InlineData("aqua", 3)]
    [InlineData("cyan", 3)]
    [InlineData("lime", 4)]
    [InlineData("fuchsia", 5)]
    [InlineData("magenta", 5)]
    [InlineData("red", 6)]
    [InlineData("yellow", 7)]
    [InlineData("white", 8)]
    [InlineData("navy", 9)]
    [InlineData("teal", 10)]
    [InlineData("green", 11)]
    [InlineData("purple", 12)]
    [InlineData("maroon", 13)]
    [InlineData("olive", 14)]
    [InlineData("gray", 15)]
    public void ReadsUnderlineColors(string name, int index)
    {
        var settings = EditorAppearanceSettings.Parse(
            $$"""{"errorUnderline": "{{name}}", "approximationUnderline": "{{name}}"}""");
        Check(settings);
        Assert.Equal(index, settings.ErrorUnderline);
        Assert.Equal(index, settings.ApproximationUnderline);
    }

    [Theory]
    [InlineData("\"Red\"")]
    [InlineData("\"#FF0000\"")]
    [InlineData("\"silver\"")]
    [InlineData("\"grey\"")]
    [InlineData("\"\"")]
    [InlineData("\" red\"")]
    [InlineData("6")]
    public void RejectsInvalidUnderlineColors(string value)
    {
        var settings = EditorAppearanceSettings.Parse(
            $$"""{"errorUnderline": {{value}}, "approximationUnderline": {{value}}}""");
        Check(settings, ignored: ["approximationUnderline", "errorUnderline"]);
        Assert.Null(settings.ErrorUnderline);
        Assert.Null(settings.ApproximationUnderline);
    }

    [Theory]
    [InlineData("{}")]
    [InlineData("""{"errorUnderline": null, "approximationUnderline": null}""")]
    public void OmitsMissingAndNullUnderlineColors(string text)
    {
        var settings = EditorAppearanceSettings.Parse(text);
        Check(settings);
        Assert.Null(settings.ErrorUnderline);
        Assert.Null(settings.ApproximationUnderline);
    }

    [Theory]
    [InlineData("{}")]
    [InlineData("[]")]
    [InlineData("""{"fontFamily": null, "fontSize": null}""")]
    [InlineData("""{"background": null, "foreground": null, "bracketBackground": null}""")]
    public void OmitsMissingAndNullItems(string text) => Check(EditorAppearanceSettings.Parse(text));

    [Theory]
    [InlineData("")]
    [InlineData("{")]
    [InlineData("\"x\"")]
    [InlineData("{'a': 1}")]
    [InlineData("""{"a": 1} x""")]
    [InlineData("""{"fontFamily": "A", "fontFamily": "B"}""")]
    public void ReportsUnreadableText(string text) => Check(EditorAppearanceSettings.Parse(text), unreadable: true);

    [Theory]
    [InlineData("""{"a": 1,}""")]
    [InlineData(""" {"a": 1} """)]
    public void AcceptsTrailingCommaAndSurroundingWhitespace(string text) =>
        Check(EditorAppearanceSettings.Parse(text), ignored: ["a"]);

    [Fact]
    public void SkipsLeadingByteOrderMark() =>
        Check(EditorAppearanceSettings.Parse("\uFEFF{\"fontSize\": 12}"), size: 12);

    [Fact]
    public void TrimsFamilyName() =>
        Check(EditorAppearanceSettings.Parse("""{"fontFamily": "  Consolas  "}"""), family: "Consolas");

    [Theory]
    [InlineData("""{"fontFamily": "   "}""")]
    [InlineData("""{"fontFamily": 1}""")]
    public void RejectsInvalidFamily(string text) => Check(EditorAppearanceSettings.Parse(text), ignored: ["fontFamily"]);

    [Theory]
    [InlineData("6", 6)]
    [InlineData("72", 72)]
    [InlineData("9.5", 9.5)]
    [InlineData("1e1", 10)]
    public void ReadsPointSize(string number, double size) =>
        Check(EditorAppearanceSettings.Parse($$"""{"fontSize": {{number}}}"""), size: size);

    [Theory]
    [InlineData("5.9")]
    [InlineData("72.5")]
    [InlineData("0")]
    [InlineData("-1")]
    [InlineData("12345678901")]
    [InlineData("\"11\"")]
    [InlineData("true")]
    [InlineData("[1]")]
    [InlineData("{}")]
    public void RejectsInvalidSize(string value) =>
        Check(EditorAppearanceSettings.Parse($$"""{"fontSize": {{value}}}"""), ignored: ["fontSize"]);

    [Theory]
    [InlineData("#1e1e1e", 0x1E1E1E)]
    [InlineData("#ABCDEF", 0xABCDEF)]
    public void ReadsHexColors(string color, int rgb) =>
        Check(EditorAppearanceSettings.Parse($$"""{"background": "{{color}}"}"""), background: rgb);

    [Theory]
    [InlineData("\"red\"")]
    [InlineData("\"#FFF\"")]
    [InlineData("\"FFE38C\"")]
    [InlineData("\"#1E1E1E \"")]
    [InlineData("\"#GGGGGG\"")]
    [InlineData("\"#1E1E1E1E\"")]
    [InlineData("1973790")]
    public void RejectsInvalidColors(string value) =>
        Check(EditorAppearanceSettings.Parse($$"""{"background": {{value}}}"""), ignored: ["background"]);

    [Fact]
    public void MatchesKeysCaseSensitively() =>
        Check(EditorAppearanceSettings.Parse("""{"FontSize": 11, "fontSize": 12, "color": "#000000"}"""),
            size: 12, ignored: ["FontSize", "color"]);

    [Fact]
    public void KeepsValidItemsAlongsideInvalidOnes() =>
        Check(EditorAppearanceSettings.Parse("""{"fontSize": 99, "foreground": "#010203"}"""),
            foreground: 0x010203, ignored: ["fontSize"]);

    [Fact]
    public void ReportsUnknownAndInvalidKeysInOrdinalOrder() =>
        Check(EditorAppearanceSettings.Parse("""{"zeta": 1, "background": "x", "Alpha": 2, "fontSize": "1"}"""),
            ignored: ["Alpha", "background", "fontSize", "zeta"]);

    [Fact]
    public void RejectsNullText() =>
        Assert.Throws<ArgumentNullException>("text", () => EditorAppearanceSettings.Parse(null!));
}
