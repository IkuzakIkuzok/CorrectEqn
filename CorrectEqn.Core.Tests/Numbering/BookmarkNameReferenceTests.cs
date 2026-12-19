using CorrectEqn.Core.Numbering;
using System;
using System.Globalization;
using System.Linq;
using System.Text;
using Xunit;

namespace CorrectEqn.Core.Tests.Numbering;

// Compares EquationLabels.TryGetBookmarkName and LabelOf with their implementation before task
// 20261217-bookmark-name-alloc, which built a string per character. The copies below are that implementation.
public sealed class BookmarkNameReferenceTests
{
    private static readonly string LabelAlphabet = "az09AZ:-._ \u00e9\u5f0f\uffff\ud835\udc65";
    private static readonly string NameAlphabet = "az09AZ_chdukxf-\u00e9";

    public static TheoryData<string> FixedLabels => new(
        "", "a", "eq1", "eq:a", "X.y-z_1", "A", "\u5f0f", "a:b1", "\ud835", "\udc65", "\ud835\udc65", " ",
        new string('a', 36), new string('a', 37), new string('a', 37) + ":",
        new string('a', 33) + "A", new string('a', 34) + "A", new string('a', 30) + "\u5f0f", new string('a', 31) + "\u5f0f",
        new string('a', 34) + ":", new string('a', 35) + ":", new string('9', 36), "A" + new string('a', 33));

    [Theory]
    [MemberData(nameof(FixedLabels), DisableDiscoveryEnumeration = true)]
    public void EncodesFixedLabelsAsBefore(string label) => AssertEncodesAsBefore(label);

    [Fact]
    public void EncodesRandomLabelsAsBefore()
    {
        var random = new Random(20261217);
        for (var n = 0; n < 5000; n++)
            AssertEncodesAsBefore(RandomString(random, LabelAlphabet, random.Next(0, 46)));
    }

    [Fact]
    public void PlainLabelsAreThePrefixedLabel()
    {
        Assert.True(EquationLabels.TryGetBookmarkName("eq1", out var name));
        Assert.Equal("CEq_eq1", name);
        Assert.True(EquationLabels.TryGetBookmarkName(new string('z', 36), out name));
        Assert.Equal("CEq_" + new string('z', 36), name);
    }

    public static TheoryData<string> FixedNames => new(
        "", "CEq_", "ceq_", "CEq", "CEq_eq1", "CEQ_EQ1", "CEq_eq_cenergy", "CEQ_EQ_CENERGY", "CEq__x5f0f1", "CEq__X5F0F1",
        "CEq__x5F0f1", "CEq__xd835_xdc65", "CEq_a_x0020b", "CEq_x0061", "CEq_" + new string('a', 36), "CEq_" + new string('a', 37),
        "CEq__ka", "CEq__k", "CEq__k1", "CEq__kA", "CEq_a_", "CEq__x12", "CEq__x123", "CEq__x123g", "CEq__xffff", "CEq_\u00e9",
        // Shorter-form characters written with _x are not canonical.
        "CEq__x0061", "CEq__x0041", "CEq__x0031", "CEq__x003a", "CEq__x002d", "CEq__x002e", "CEq__x005f", "CEq__x0030",
        "CEq__x005a", "CEq__x007a", "CEq__x0039", "CEq__x0040", "CEq__x005b", "CEq__x0060", "CEq__x007b", "CEq__x002f",
        // The rows of EquationReferenceTests.RejectsNoncanonicalNames.
        "eq_cenergy", "CEq_a_z", "CEq_a_x12", "CEq_a_k1", "CEq_a_k", "CEq_a_x0061", "CEq_a_x0041", "CEq_a_x0031", "CEq_a_x003a",
        "CEq_a_x002d", "CEq_a_x002e", "CEq_a_x005f", "CEq_a-b", "CEq_a_", "CEq_é");

    [Theory]
    [MemberData(nameof(FixedNames))]
    public void DecodesFixedNamesAsBefore(string name) => AssertDecodesAsBefore(name);

    [Fact]
    public void DecodesNamesOfValidLabelsAsBefore()
    {
        var random = new Random(1217);
        for (var n = 0; n < 5000; n++)
        {
            var label = RandomString(random, LabelAlphabet, random.Next(1, 37));
            if (!ReferenceTryGetBookmarkName(label, out var name)) continue;
            AssertDecodesAsBefore(name!);
            AssertDecodesAsBefore(name!.ToUpperInvariant());
            AssertDecodesAsBefore(new string([.. name.Select(c => random.Next(2) == 0 ? char.ToUpperInvariant(c) : c)]));
        }
    }

    [Fact]
    public void DecodesRandomNamesAsBefore()
    {
        var random = new Random(2026);
        string[] heads = ["CEq_", "ceq_", "CEQ_", "", "CEq"];
        for (var n = 0; n < 5000; n++)
        {
            var name = new StringBuilder(heads[random.Next(heads.Length)]);
            var length = random.Next(0, 42);
            for (var i = 0; i < length; i++)
            {
                var kind = random.Next(10);
                if (kind < 2) name.Append("_x").Append(random.Next(0, 0x10000).ToString(random.Next(2) == 0 ? "x4" : "X4", CultureInfo.InvariantCulture));
                else if (kind < 3) name.Append("_x00").Append("61413a2d2e5f30".Substring(2 * random.Next(7), 2));
                else name.Append(NameAlphabet[random.Next(NameAlphabet.Length)]);
            }
            AssertDecodesAsBefore(name.ToString());
        }
    }

    private static void AssertEncodesAsBefore(string label)
    {
        var expected = ReferenceTryGetBookmarkName(label, out var expectedName);
        Assert.Equal(expected, EquationLabels.TryGetBookmarkName(label, out var name));
        Assert.Equal(expectedName, name);
    }

    private static void AssertDecodesAsBefore(string name) => Assert.Equal(ReferenceLabelOf(name), EquationLabels.LabelOf(name));

    private static string RandomString(Random random, string alphabet, int length)
    {
        var result = new char[length];
        for (var i = 0; i < length; i++) result[i] = alphabet[random.Next(alphabet.Length)];
        return new string(result);
    }

    private static bool ReferenceTryGetBookmarkName(string label, out string? name)
    {
        name = null;
        if (label.Length == 0) return false;
        var encoded = new StringBuilder();
        foreach (var c in label)
        {
            encoded.Append(c switch
            {
                >= 'a' and <= 'z' or >= '0' and <= '9' => c.ToString(),
                ':' => "_c",
                '-' => "_h",
                '.' => "_d",
                '_' => "_u",
                >= 'A' and <= 'Z' => "_k" + char.ToLowerInvariant(c),
                _ => "_x" + ((int)c).ToString("x4", CultureInfo.InvariantCulture),
            });
            if (encoded.Length > 36) return false;
        }
        name = EquationLabels.Prefix + encoded;
        return true;
    }

    private static string? ReferenceLabelOf(string bookmarkName)
    {
        if (!bookmarkName.StartsWith(EquationLabels.Prefix, StringComparison.OrdinalIgnoreCase) || bookmarkName.Length > 40
            || bookmarkName.Any(c => c > 127)) return null;
        var text = bookmarkName.Substring(EquationLabels.Prefix.Length).ToLowerInvariant();
        var label = new StringBuilder();
        for (var i = 0; i < text.Length; i++)
        {
            var c = text[i];
            if (c is >= 'a' and <= 'z' or >= '0' and <= '9') { label.Append(c); continue; }
            if (c != '_' || ++i == text.Length) return null;
            switch (text[i])
            {
                case 'c': label.Append(':'); break;
                case 'h': label.Append('-'); break;
                case 'd': label.Append('.'); break;
                case 'u': label.Append('_'); break;
                case 'k':
                    if (++i == text.Length || text[i] is < 'a' or > 'z') return null;
                    label.Append(char.ToUpperInvariant(text[i])); break;
                case 'x':
                    if (i + 4 >= text.Length || !ushort.TryParse(text.Substring(i + 1, 4), NumberStyles.AllowHexSpecifier,
                        CultureInfo.InvariantCulture, out var value)) return null;
                    label.Append((char)value); i += 4; break;
                default: return null;
            }
        }
        var result = label.ToString();
        return ReferenceTryGetBookmarkName(result, out var canonical) && string.Equals(canonical, bookmarkName, StringComparison.OrdinalIgnoreCase)
            ? result : null;
    }
}
