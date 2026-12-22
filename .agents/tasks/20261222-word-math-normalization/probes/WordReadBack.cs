// Helper for read-back-sweep.ps1: compares the converter's OMML with the OMML read back from Word, and runs the
// writer on the read-back OMML.
using System;
using System.Collections.Generic;
using System.Linq;
using System.Reflection;
using System.Text;
using System.Xml.Linq;
using CorrectEqn.Core;
using CorrectEqn.Core.Writing;

public static class WordReadBack
{
    static readonly XNamespace m = "http://schemas.openxmlformats.org/officeDocument/2006/math";

    public static string[] SymbolCommands(string table)
    {
        var type = typeof(OmmlConverter).Assembly.GetType("CorrectEqn.Core.Latex.LatexSymbols");
        var field = type.GetField(table, BindingFlags.NonPublic | BindingFlags.Static);
        var keys = ((System.Collections.IEnumerable)field.GetValue(null)).Cast<object>()
            .Select(entry => (string)entry.GetType().GetProperty("Key").GetValue(entry, null));
        return keys.ToArray();
    }

    public static XElement Converted(string body, string mode)
    {
        var input = new LatexInput(body, (MathMode)Enum.Parse(typeof(MathMode), mode));
        return OmmlConverter.Convert(input).Descendants(m + "oMath").First();
    }

    static string Show(string text)
    {
        var parts = new List<string>();
        for (var i = 0; i < text.Length; i++)
        {
            var c = text[i];
            parts.Add(c > 126 || c < 33 || c == '-' || c == '*' || c == '\'' ? string.Format("U+{0:X4}", (int)c) : c.ToString());
        }
        return string.Join(" ", parts);
    }

    // Character differences between the m:t texts (per m:t, in document order), or a structure note.
    public static string TextDifferences(XElement converted, XElement readBack)
    {
        var a = converted.Descendants(m + "t").Select(t => t.Value).ToList();
        var b = readBack.Descendants(m + "t").Select(t => t.Value).ToList();
        var joinedA = string.Concat(a);
        var joinedB = string.Concat(b);
        var result = new List<string>();
        if (joinedA.Length != joinedB.Length)
            return "text length differs: [" + Show(joinedA) + "] vs [" + Show(joinedB) + "]";
        var pairs = new SortedSet<string>(StringComparer.Ordinal);
        for (var i = 0; i < joinedA.Length; i++)
            if (joinedA[i] != joinedB[i]) pairs.Add(Show(joinedA[i].ToString()) + "->" + Show(joinedB[i].ToString()));
        return pairs.Count == 0 ? "" : string.Join(", ", pairs);
    }

    // Element names (outside m:t text) that differ in count between the two trees.
    public static string StructureDifferences(XElement converted, XElement readBack)
    {
        Func<XElement, Dictionary<string, int>> count = e => e.DescendantsAndSelf()
            .GroupBy(x => x.Name.Namespace == m ? "m:" + x.Name.LocalName : x.Name.LocalName)
            .ToDictionary(g => g.Key, g => g.Count());
        var ca = count(converted);
        var cb = count(readBack);
        var names = new SortedSet<string>(ca.Keys.Concat(cb.Keys), StringComparer.Ordinal);
        var diffs = names.Where(n => (ca.ContainsKey(n) ? ca[n] : 0) != (cb.ContainsKey(n) ? cb[n] : 0))
            .Select(n => n + " " + (ca.ContainsKey(n) ? ca[n] : 0) + "->" + (cb.ContainsKey(n) ? cb[n] : 0));
        return string.Join(", ", diffs);
    }

    public static string Write(XElement math, string mode)
    {
        try { return "[" + OmmlLatexWriter.Write(math, (MathMode)Enum.Parse(typeof(MathMode), mode)).Replace("\n", "\\n") + "]"; }
        catch (OmmlNotWritableException e) { return "NOT WRITABLE (" + e.Construct + ")"; }
    }
}
