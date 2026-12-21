using CorrectEqn.Core.Latex;
using CorrectEqn.Core.Parsing;
using System;
using System.Collections.Generic;
using System.Linq;
using System.Xml;
using System.Xml.Linq;

namespace CorrectEqn.Core;

public static class OmmlConverter
{
    public static XElement Convert(LatexInput input) => Convert(input, LatexMacros.Empty);

    public static XElement Convert(LatexInput input, LatexMacros macros)
    {
        if (input is null) throw new ArgumentNullException(nameof(input));
        if (macros is null) throw new ArgumentNullException(nameof(macros));
        return ConvertExpanded(input, macros);
    }

    public static ApproximateConversion ConvertApproximately(LatexInput input, LatexMacros macros)
    {
        if (input is null) throw new ArgumentNullException(nameof(input));
        if (macros is null) throw new ArgumentNullException(nameof(macros));
        var approximations = new List<Approximation>();
        var paragraph = ConvertExpanded(input, macros.WithApproximations(), approximations);
        return new ApproximateConversion(paragraph, approximations.AsReadOnly());
    }

    private static XElement ConvertExpanded(LatexInput input, LatexMacros macros, List<Approximation>? approximations = null)
    {
        var (Text, Positions) = macros.Expand(input.Body, approximations);
        try
        {
            var math = new XElement(Omml.M + "oMath", new LatexParser(new LatexInput(Text, input.Mode), approximations).Parse());
            var paragraph = new XElement(Omml.W + "p", input.Mode == MathMode.Display
                ? new XElement(Omml.M + "oMathPara", math) : math);
            OmmlNesting.BreakLayoutChains(paragraph);
            OmmlNesting.Check(paragraph);
            return paragraph;
        }
        catch (LatexConversionException exception)
        {
            throw new LatexConversionException(exception.Kind, Positions[exception.Position], exception.Detail);
        }
    }
}

internal static class Omml
{
    internal static readonly XNamespace M = OpenXmlNamespaces.Math;
    internal static readonly XNamespace W = OpenXmlNamespaces.WordprocessingML;
    internal static XElement E(string name, params object?[] content) => new(M + name, content);
    internal static XElement Val(string name, string value) => E(name, new XAttribute(M + "val", value));
    internal static XElement Run(string text) => E("r", E("t", new XAttribute(XNamespace.Xml + "space", "preserve"), text));
    // Also the layout-chain breaker of OmmlNesting.BreakLayoutChains. Word's layout time was measured to depend
    // critically on how m:phant is handled (docs/WORD-BEHAVIOR.md, "Nesting depth"), and only these properties and
    // this placement were measured: after changing either, measure the chains again (tools/render/Measure-EquationLayout.ps1).
    internal static XElement ZeroSizePhantom() => E("phant",
        E("phantPr", Val("show", "0"), Val("zeroWid", "1"), Val("zeroAsc", "1"), Val("zeroDesc", "1")), E("e"));
    internal static XElement Delimiter(string begin, string end, object content) => E("d",
        E("dPr", Val("begChr", begin), Val("endChr", end)), E("e", content));
}

public static class FlatOpcPackage
{
    public static string Create(XElement paragraph, string paragraphPackage)
    {
        if (paragraph is null) throw new ArgumentNullException(nameof(paragraph));
        if (paragraphPackage is null) throw new ArgumentNullException(nameof(paragraphPackage));
        XDocument package;
        try
        {
            package = XDocument.Parse(paragraphPackage, LoadOptions.PreserveWhitespace);
        }
        catch (XmlException exception)
        {
            throw new ArgumentException("The paragraph package is not valid XML.", nameof(paragraphPackage), exception);
        }
        XNamespace pkg = "http://schemas.microsoft.com/office/2006/xmlPackage";
        var body = package.Root?.Elements(pkg + "part")
            .FirstOrDefault(part => (string?)part.Attribute(pkg + "name") == "/word/document.xml")
            ?.Element(pkg + "xmlData")?.Element(Omml.W + "document")?.Element(Omml.W + "body")
            ?? throw new ArgumentException("The paragraph package has no main document body.", nameof(paragraphPackage));
        var properties = body.Descendants(Omml.W + "p").FirstOrDefault()?.Element(Omml.W + "pPr");
        var replacement = new XElement(Omml.W + "p");
        if (properties is not null)
        {
            var copy = new XElement(properties);
            copy.Elements(Omml.W + "sectPr").Remove();
            replacement.Add(copy);
        }
        replacement.Add(paragraph.Elements().Where(child => child.Name != Omml.W + "pPr").Select(child => new XElement(child)));
        body.ReplaceNodes(replacement);
        return package.ToString(SaveOptions.DisableFormatting);
    }

    public static string Create(XElement paragraph)
    {
        ArgumentNullException.ThrowIfNull(paragraph);
        XNamespace pkg = "http://schemas.microsoft.com/office/2006/xmlPackage";
        XNamespace rel = "http://schemas.openxmlformats.org/package/2006/relationships";
        return new XElement(pkg + "package", new XAttribute(XNamespace.Xmlns + "pkg", pkg),
            new XElement(pkg + "part", new XAttribute(pkg + "name", "/_rels/.rels"),
                new XAttribute(pkg + "contentType", "application/vnd.openxmlformats-package.relationships+xml"),
                new XElement(pkg + "xmlData", new XElement(rel + "Relationships",
                    new XElement(rel + "Relationship", new XAttribute("Id", "rId1"),
                        new XAttribute("Type", "http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument"),
                        new XAttribute("Target", "word/document.xml"))))),
            new XElement(pkg + "part", new XAttribute(pkg + "name", "/word/document.xml"),
                new XAttribute(pkg + "contentType", "application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"),
                new XElement(pkg + "xmlData", new XElement(Omml.W + "document",
                    new XAttribute(XNamespace.Xmlns + "w", Omml.W), new XAttribute(XNamespace.Xmlns + "m", Omml.M),
                    new XElement(Omml.W + "body", new XElement(paragraph)))))).ToString(SaveOptions.DisableFormatting);
    }
}
