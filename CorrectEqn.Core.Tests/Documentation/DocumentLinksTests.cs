using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Text.RegularExpressions;
using Xunit;

namespace CorrectEqn.Core.Tests.Documentation;

// Links between repository documents stay relative, so a page opened at a release tag links to the same release
// (spec 20261220-docs-split).
public sealed class DocumentLinksTests
{
    private const string AbsoluteBlobPrefix = "https://github.com/IkuzakIkuzok/CorrectEqn/blob/";

    private static readonly Regex FencedBlock = new(@"^```.*?^```", RegexOptions.Multiline | RegexOptions.Singleline);
    private static readonly Regex CodeSpan = new(@"`[^`\r\n]*`");
    private static readonly Regex Link = new(@"\]\(([^)\s]+)\)");

    [Theory]
    [InlineData("README.md")]
    [InlineData("README.ja.md")]
    [InlineData("docs/USAGE.md")]
    [InlineData("docs/USAGE.ja.md")]
    [InlineData("docs/LATEX-REFERENCE.md")]
    [InlineData("docs/LATEX-REFERENCE.ja.md")]
    [InlineData("docs/DEVELOPMENT.md")]
    public void LinksAreRelativeAndResolve(string file)
    {
        var path = Path.Combine(RepositoryRoot(), file);
        var errors = LinkErrors(File.ReadAllText(path), Path.GetDirectoryName(path)!);
        Assert.True(errors.Count == 0, file + ":\n" + string.Join("\n", errors));
    }

    [Theory]
    [InlineData("[guide](USAGE.md)", 0)]
    [InlineData("[guide](USAGE.md#macros)", 0)]
    [InlineData("[section](#macros)", 0)]
    [InlineData("[releases](https://github.com/IkuzakIkuzok/CorrectEqn/releases)", 0)]
    [InlineData("`\\sqrt[n](x)` and\n```latex\n[a](missing.md)\n```", 0)]
    [InlineData("[guide](MISSING.md)", 1)]
    [InlineData("[guide](https://github.com/IkuzakIkuzok/CorrectEqn/blob/main/docs/USAGE.md)", 1)]
    public void LinkErrorsReportBrokenAndAbsoluteLinks(string markdown, int expected) =>
        Assert.Equal(expected, LinkErrors(markdown, Path.Combine(RepositoryRoot(), "docs")).Count);

    private static List<string> LinkErrors(string markdown, string directory)
    {
        var text = CodeSpan.Replace(FencedBlock.Replace(markdown, ""), "");
        var errors = new List<string>();
        foreach (var target in Link.Matches(text).Cast<Match>().Select(match => match.Groups[1].Value))
        {
            if (target.StartsWith(AbsoluteBlobPrefix, StringComparison.Ordinal)) errors.Add("absolute link: " + target);
            else if (target.Contains("://") || target.StartsWith("mailto:", StringComparison.Ordinal) || target.StartsWith("#", StringComparison.Ordinal)) continue;
            else if (!File.Exists(Path.Combine(directory, Uri.UnescapeDataString(target.Split('#')[0])))) errors.Add("missing target: " + target);
        }
        return errors;
    }

    private static string RepositoryRoot()
    {
        var root = new DirectoryInfo(AppContext.BaseDirectory);
        while (root is not null && !File.Exists(Path.Combine(root.FullName, "CorrectEqn.slnx"))) root = root.Parent;
        Assert.True(root is not null, "Repository root containing CorrectEqn.slnx was not found.");
        return root!.FullName;
    }
}
