using CorrectEqn.Core.Latex;
using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Text.RegularExpressions;
using Xunit;

namespace CorrectEqn.Core.Tests.Documentation;

public sealed class ReferenceConsistencyTests
{
    // Copied from TeX Live 2024 via task 20261212-amssymb-aliases/amssymb-names.txt.
    // Independent of the production tables, including aliases and composites.
    private static readonly HashSet<string> AmsNames = Words(
        "angle approxeq backepsilon backprime backsim backsimeq barwedge Bbbk " +
        "because beth between bigstar blacklozenge blacksquare blacktriangle blacktriangledown " +
        "blacktriangleleft blacktriangleright Box boxdot boxminus boxplus boxtimes bumpeq " +
        "Bumpeq Cap centerdot checkmark circeq circlearrowleft circlearrowright circledast " +
        "circledcirc circleddash circledR circledS complement Cup curlyeqprec curlyeqsucc " +
        "curlyvee curlywedge curvearrowleft curvearrowright daleth dasharrow dashleftarrow dashrightarrow " +
        "diagdown diagup Diamond digamma divideontimes Doteq doteqdot dotplus " +
        "doublebarwedge doublecap doublecup downdownarrows downharpoonleft downharpoonright eqcirc eqsim " +
        "eqslantgtr eqslantless eth fallingdotseq Finv Game geqq geqslant " +
        "ggg gggtr gimel gnapprox gneq gneqq gnsim gtrapprox " +
        "gtrdot gtreqless gtreqqless gtrless gtrsim gvertneqq hbar hslash " +
        "intercal Join leadsto leftarrowtail leftleftarrows leftrightarrows leftrightharpoons leftrightsquigarrow " +
        "leftthreetimes leqq leqslant lessapprox lessdot lesseqgtr lesseqqgtr lessgtr " +
        "lesssim lhd llcorner Lleftarrow lll llless lnapprox lneq " +
        "lneqq lnsim looparrowleft looparrowright lozenge lrcorner Lsh ltimes " +
        "lvertneqq maltese measuredangle mho multimap ncong nexists ngeq " +
        "ngeqq ngeqslant ngtr nleftarrow nLeftarrow nLeftrightarrow nleftrightarrow nleq " +
        "nleqq nleqslant nless nmid nparallel nprec npreceq nrightarrow " +
        "nRightarrow nshortmid nshortparallel nsim nsubseteq nsubseteqq nsucc nsucceq " +
        "nsupseteq nsupseteqq ntriangleleft ntrianglelefteq ntriangleright ntrianglerighteq nvdash nVdash " +
        "nvDash nVDash pitchfork precapprox preccurlyeq precnapprox precneqq precnsim " +
        "precsim restriction rhd rightarrowtail rightleftarrows rightleftharpoons rightrightarrows rightsquigarrow " +
        "rightthreetimes risingdotseq Rrightarrow Rsh rtimes shortmid shortparallel smallfrown " +
        "smallsetminus smallsmile sphericalangle sqsubset sqsupset square Subset subseteqq " +
        "subsetneq subsetneqq succapprox succcurlyeq succnapprox succneqq succnsim succsim " +
        "Supset supseteqq supsetneq supsetneqq therefore thickapprox thicksim triangledown " +
        "trianglelefteq triangleq trianglerighteq twoheadleftarrow twoheadrightarrow ulcorner unlhd unrhd " +
        "upharpoonleft upharpoonright upuparrows urcorner varkappa varnothing varpropto varsubsetneq " +
        "varsubsetneqq varsupsetneq varsupsetneqq vartriangle vartriangleleft vartriangleright Vdash vDash " +
        "veebar Vvdash yen");

    private static readonly HashSet<string> LowercaseGreek = Words(
        "alpha beta gamma delta epsilon zeta eta theta iota kappa lambda mu nu xi omicron pi rho sigma tau upsilon phi chi psi omega");

    private static readonly string[] EnglishHeadings = ["## Supported LaTeX", "## Approximate conversion", "## Not supported"];
    private static readonly string[] JapaneseHeadings = ["## 対応している LaTeX", "## 近似変換", "## 対応していないもの"];

    [Fact]
    public void C1SupportedNamesAreSupported() => AssertClean(SupportedErrors(ReadSections("docs/LATEX-REFERENCE.md", EnglishHeadings)));

    [Fact]
    public void C2UnsupportedNamesAreRejected() => AssertClean(UnsupportedErrors(ReadSections("docs/LATEX-REFERENCE.md", EnglishHeadings)));

    [Fact]
    public void C3AmssymbClaimIsComplete() => AssertClean(AmsErrors(ReadSections("docs/LATEX-REFERENCE.md", EnglishHeadings)));

    [Fact]
    public void C4TableNamesAreDocumented() => AssertClean(CoverageErrors(ReadSections("docs/LATEX-REFERENCE.md", EnglishHeadings)));

    [Fact]
    public void C5ApproximatePairsMatchImplementation() => AssertClean(ApproximationErrors(ReadSections("docs/LATEX-REFERENCE.md", EnglishHeadings)));

    [Fact]
    public void C6TranslationsAgree() => AssertClean(TranslationErrors(
        ReadSections("docs/LATEX-REFERENCE.md", EnglishHeadings), ReadSections("docs/LATEX-REFERENCE.ja.md", JapaneseHeadings)));

    [Fact]
    public void ReferenceMutationsExposeInconsistencies()
    {
        // Mutations pick their targets from the reference itself, so reference edits do not break this test.
        var original = ReadSections("docs/LATEX-REFERENCE.md", EnglishHeadings);
        var sections = (string[])original.Clone();
        sections[0] += "\n`\\foo` `\\AnotherUnknown`";
        Assert.Equal(["AnotherUnknown", "foo"], SupportedErrors(sections).OrderBy(name => name, StringComparer.Ordinal));

        var documented = Names(original[0]).OrderBy(name => name, StringComparer.Ordinal).First(name =>
            LatexSymbols.Characters.ContainsKey(name) && !AmsNames.Contains(name) && !LowercaseGreek.Contains(name));
        sections = (string[])original.Clone();
        sections[0] = WithoutCommand(sections[0], documented);
        Assert.Equal([documented], CoverageErrors(sections));

        var excluded = Names(original[2]).OrderBy(name => name, StringComparer.Ordinal)
            .First(name => AmsNames.Contains(name) && IsRejected(name, "\\" + name));
        sections = (string[])original.Clone();
        sections[2] = WithoutCommand(sections[2], excluded);
        Assert.Equal([excluded], AmsErrors(sections));

        sections = (string[])original.Clone();
        sections[1] = string.Join("\n", sections[1].Split('\n').Where(line => !line.StartsWith("- ", StringComparison.Ordinal)))
            + "\n- `\\foo` → `\\bar`";
        var approximationErrors = ApproximationErrors(sections).ToArray();
        Assert.Contains(@"\foo → \bar", approximationErrors);
        Assert.Equal(LatexApproximations.Entries.Count + 1, approximationErrors.Length);

        var english = (string[])original.Clone();
        english[1] += "\n- `\\shortmid` → `\\bar`";
        Assert.Contains(TranslationErrors(english, ReadSections("docs/LATEX-REFERENCE.ja.md", JapaneseHeadings)),
            error => error.Contains(@"\shortmid → \bar"));

        var supported = Names(original[0]).OrderBy(name => name, StringComparer.Ordinal)
            .First(name => !IsRejected(name, "\\" + name));
        sections = (string[])original.Clone();
        sections[2] += "\n`\\" + supported + "`";
        AssertClean(UnsupportedErrors(sections));
    }

    private static string WithoutCommand(string section, string name) =>
        Regex.Replace(section, @"\\" + name + "(?![A-Za-z])", "");

    [Fact]
    public void ContextSpecificCommandsRemainDescribableInBothLanguages()
    {
        var english = ReadSections("docs/LATEX-REFERENCE.md", EnglishHeadings);
        var japanese = ReadSections("docs/LATEX-REFERENCE.ja.md", JapaneseHeadings);
        english[0] += "\n`\\ref{…}` and `\\eqref{…}` work in body text only, and `\\tag{…}` only in display environments.";
        japanese[0] += "\n`\\ref{…}` と `\\eqref{…}` は本文中でのみ、`\\tag{…}` は別行立ての環境の中でのみ使えます。";
        english[2] += "\n`\\tag` inside `aligned`, `\\middle` outside `\\left … \\right`, `\\limits` after a function";
        japanese[2] += "\n`aligned` の中の `\\tag`、`\\left … \\right` の外の `\\middle`、関数の後の `\\limits`";
        AssertClean(SupportedErrors(english).Concat(UnsupportedErrors(english)).Concat(AmsErrors(english))
            .Concat(CoverageErrors(english)).Concat(ApproximationErrors(english)).Concat(TranslationErrors(english, japanese)));
    }

    private static IEnumerable<string> SupportedErrors(string[] sections)
    {
        var exceptions = Names(sections[1]);
        exceptions.UnionWith(Names(sections[2]));
        return Names(sections[0]).Where(name => !exceptions.Contains(name) && !IsSupported(name, sections[0]));
    }

    private static IEnumerable<string> UnsupportedErrors(string[] sections)
    {
        var supported = Names(sections[0]);
        return Names(sections[2]).Where(name => !supported.Contains(name) && !IsRejected(name, "\\" + name));
    }

    private static IEnumerable<string> AmsErrors(string[] sections)
    {
        var unsupported = Names(sections[2]);
        return AmsNames.Where(name => !unsupported.Contains(name) && IsRejected(name, "\\" + name));
    }

    private static IEnumerable<string> CoverageErrors(string[] sections)
    {
        var named = Names(sections[0]);
        var greekRange = named.Contains("alpha") && named.Contains("omega");
        var commands = LatexSymbols.Characters.Keys.Concat(LatexSymbols.Nary.Keys).Concat(LatexSymbols.Accents.Keys)
            .Concat(LatexSymbols.Functions).Concat(LatexSymbols.LimitFunctions);
        var environments = LatexSymbols.Environments.Concat(LatexSymbols.DisplayEnvironments);
        var environmentWords = Words(string.Join(" ", Spans(sections[0])));
        return commands.Where(name => Regex.IsMatch(name, @"\A[A-Za-z]+\z") && !named.Contains(name)
                && !AmsNames.Contains(name) && !(greekRange && LowercaseGreek.Contains(name)))
            .Concat(environments.Where(name => Regex.IsMatch(name, @"\A[A-Za-z]+\z") && !named.Contains(name)
                && !environmentWords.Contains(name) && !AmsNames.Contains(name)
                && !(greekRange && LowercaseGreek.Contains(name))));
    }

    private static IEnumerable<string> ApproximationErrors(string[] sections)
    {
        var listed = Pairs(sections[1], "removed");
        var implemented = new HashSet<(string Original, string Replacement)>(LatexApproximations.Entries
            .Select(entry => (entry.Display.Original, entry.Display.Replacement)));
        foreach (var error in PairDifferences(listed, implemented)) yield return error;
        foreach (var (Original, Replacement) in listed)
        {
            // Argument-bearing examples such as \pmb{x} are not standalone command probes.
            if (!Regex.IsMatch(Original, @"\A\\[A-Za-z]+\z")) continue;
            if (!IsRejected(Original.Substring(1), Original)) yield return Original;
        }
    }

    private static IEnumerable<string> TranslationErrors(string[] english, string[] japanese)
    {
        for (var index = 0; index < EnglishHeadings.Length; index++)
        {
            var difference = Names(english[index]);
            difference.SymmetricExceptWith(Names(japanese[index]));
            foreach (var name in difference) yield return EnglishHeadings[index] + ": \\" + name;
        }
        foreach (var error in PairDifferences(Pairs(english[1], "removed"), Pairs(japanese[1], "削除")))
            yield return EnglishHeadings[1] + ": " + error;
    }

    private static IEnumerable<string> PairDifferences(HashSet<(string Original, string Replacement)> left,
        HashSet<(string Original, string Replacement)> right) => left.Except(right).Concat(right.Except(left))
        .Select(pair => pair.Original + " → " + (pair.Replacement.Length == 0 ? "removed" : pair.Replacement));

    private static HashSet<(string Original, string Replacement)> Pairs(string section, string removalToken)
    {
        var pairs = new HashSet<(string Original, string Replacement)>();
        foreach (var line in section.Split('\n').Where(line => line.StartsWith("- ", StringComparison.Ordinal)))
        {
            foreach (Match match in Regex.Matches(line, @"`([^`]+)`\s*→\s*(?:`([^`]*)`|" + Regex.Escape(removalToken) + @"(?=$|[\s;。]))"))
                pairs.Add((match.Groups[1].Value, match.Groups[2].Value));
        }
        return pairs;
    }

    private static bool IsSupported(string name, string section) => !IsRejected(name, "\\" + name)
        || Spans(section).Where(span => NamesInSpan(span).Contains(name))
            .Any(span => !IsRejected(name, span.Replace("…", "x")));

    private static bool IsRejected(string name, string source)
    {
        try
        {
            OmmlConverter.Convert(new LatexInput(source, MathMode.Display));
            return false;
        }
        catch (LatexConversionException error)
        {
            // Missing arguments and context errors do not mean that the command is unknown.
            return error.Kind == LatexErrorKind.UnsupportedCommand && error.Detail == "\\" + name;
        }
    }

    private static IEnumerable<string> Spans(string section) => Regex.Matches(section, @"`([^`\r\n]*)`")
        .Cast<Match>().Select(match => match.Groups[1].Value);

    private static IEnumerable<string> NamesInSpan(string span) => Regex.Matches(span, @"\\([A-Za-z]+)")
        .Cast<Match>().Select(match => match.Groups[1].Value);

    private static HashSet<string> Names(string section) => new(Spans(section).SelectMany(NamesInSpan), StringComparer.Ordinal);

    private static HashSet<string> Words(string text) => new(Regex.Split(text, @"\s+").Where(word => word.Length != 0), StringComparer.Ordinal);

    private static string[] ReadSections(string filename, string[] headings)
    {
        var root = new DirectoryInfo(AppContext.BaseDirectory);
        while (root is not null && !File.Exists(Path.Combine(root.FullName, "CorrectEqn.slnx"))) root = root.Parent;
        Assert.True(root is not null, "Repository root containing CorrectEqn.slnx was not found.");
        var lines = File.ReadAllLines(Path.Combine(root!.FullName, filename));
        var missing = headings.Where(heading => !lines.Contains(heading)).ToArray();
        Assert.True(missing.Length == 0, filename + ": missing headings: " + string.Join(", ", missing));
        return [.. headings.Select(heading => string.Join("\n", lines.Skip(Array.IndexOf(lines, heading) + 1)
            .TakeWhile(line => !line.StartsWith("## ", StringComparison.Ordinal))))];
    }

    private static void AssertClean(IEnumerable<string> errors)
    {
        var all = errors.Distinct(StringComparer.Ordinal).OrderBy(error => error, StringComparer.Ordinal).ToArray();
        Assert.True(all.Length == 0, "LaTeX reference inconsistencies:\n" + string.Join("\n", all));
    }
}
