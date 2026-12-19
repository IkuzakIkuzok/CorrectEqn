using System.Linq;
using System.Xml.Linq;
using Xunit;

namespace CorrectEqn.Core.Tests.Conversion;

public sealed class TableCellPackageTests
{
    private static readonly XNamespace W = "http://schemas.openxmlformats.org/wordprocessingml/2006/main";
    private static readonly XNamespace Pkg = "http://schemas.microsoft.com/office/2006/xmlPackage";

    [Theory]
    [InlineData(false)]
    [InlineData(true)]
    public void CopiesCellFormattingAndPreservesRestOfPackage(bool sectionBreak)
    {
        var properties = Properties("Heading1");
        var expected = new XElement(properties);
        if (sectionBreak)
            properties.Add(new XElement(W + "sectPr", new XElement(W + "type", new XAttribute(W + "val", "nextPage"))));
        var package = Package(Table(new XElement(W + "p", properties,
            new XElement(W + "r", new XElement(W + "t", "original")))), new XElement(W + "p"));

        AssertConversion(package, expected);
    }

    [Theory]
    [InlineData(1)]
    [InlineData(2)]
    [InlineData(4)]
    public void CopiesFirstParagraphAtAnyTableDepth(int depth)
    {
        var properties = Properties("A");
        var table = Table(new XElement(W + "p", properties));
        for (var level = 0; level < depth; level++)
            table = Table(table, new XElement(W + "p", Properties("B")));
        var package = Package(table, new XElement(W + "p", Properties("Trailing")));

        AssertConversion(package, properties);
    }

    [Fact]
    public void DoesNotUseLaterPropertiesWhenFirstCellParagraphHasNone()
    {
        var package = Package(Table(new XElement(W + "p", new XElement(W + "r", new XElement(W + "t", "plain")))),
            new XElement(W + "p", Properties("Trailing")));

        AssertConversion(package, null);
    }

    private static XElement Properties(string style) => new(W + "pPr",
        new XElement(W + "pStyle", new XAttribute(W + "val", style)),
        new XElement(W + "jc", new XAttribute(W + "val", "center")),
        new XElement(W + "numPr", new XElement(W + "ilvl", new XAttribute(W + "val", "0")),
            new XElement(W + "numId", new XAttribute(W + "val", "1"))));

    private static XElement Table(params XElement[] content) => new(W + "tbl",
        new XElement(W + "tblPr", new XElement(W + "tblW", new XAttribute(W + "w", "3000"), new XAttribute(W + "type", "dxa"))),
        new XElement(W + "tblGrid", new XElement(W + "gridCol", new XAttribute(W + "w", "3000"))),
        new XElement(W + "tr", new XElement(W + "tc",
            new XElement(W + "tcPr", new XElement(W + "tcW", new XAttribute(W + "w", "3000"), new XAttribute(W + "type", "dxa"))), content)));

    private static XElement Package(XElement table, XElement trailingParagraph)
    {
        var package = XElement.Parse(FlatOpcPackage.Create(new XElement(W + "p")));
        package.SetAttributeValue(XNamespace.Xmlns + "custom", "urn:custom");
        package.SetAttributeValue(XNamespace.Get("urn:custom") + "attribute", "kept");
        Body(package).ReplaceNodes(table, trailingParagraph, new XElement(W + "sectPr"));
        package.Add(new XElement(Pkg + "part", new XAttribute(Pkg + "name", "/word/styles.xml"),
            new XAttribute(Pkg + "contentType", "application/vnd.openxmlformats-officedocument.wordprocessingml.styles+xml"),
            new XElement(Pkg + "xmlData", new XElement(W + "styles", new XElement(W + "style", new XAttribute(W + "styleId", "Heading1"))))));
        return XElement.Parse(package.ToString());
    }

    private static XElement Body(XElement package) => package.Elements(Pkg + "part")
        .Single(part => (string?)part.Attribute(Pkg + "name") == "/word/document.xml")
        .Element(Pkg + "xmlData")!.Element(W + "document")!.Element(W + "body")!;

    private static void AssertConversion(XElement package, XElement? expectedProperties)
    {
        var paragraph = OmmlConverter.Convert(new LatexInput("x^2", MathMode.Inline));
        var expectedParagraph = new XElement(W + "p", expectedProperties, paragraph.Elements());
        paragraph.AddFirst(Properties("IgnoredConvertedStyle"));
        var originalParagraph = new XElement(paragraph);
        var originalPackage = new XElement(package);

        var actual = XElement.Parse(FlatOpcPackage.Create(paragraph, package.ToString()));

        Assert.True(XNode.DeepEquals(expectedParagraph, Assert.Single(Body(actual).Elements())));
        Assert.Empty(Body(actual).Descendants(W + "tbl"));
        var expectedPackage = new XElement(package);
        Body(expectedPackage).ReplaceNodes(expectedParagraph);
        Assert.True(XNode.DeepEquals(expectedPackage, actual));
        Assert.True(XNode.DeepEquals(originalParagraph, paragraph));
        Assert.Null(paragraph.Parent);
        Assert.True(XNode.DeepEquals(originalPackage, package));
    }
}
