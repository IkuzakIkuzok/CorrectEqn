using System;
using System.Linq;
using System.Xml.Linq;
using Xunit;

namespace CorrectEqn.Core.Tests.Conversion;

public sealed class ParagraphPackageTests
{
    private static readonly XNamespace W = "http://schemas.openxmlformats.org/wordprocessingml/2006/main";
    private static readonly XNamespace Pkg = "http://schemas.microsoft.com/office/2006/xmlPackage";

    private static XElement Package() => XElement.Parse("""
        <pkg:package xmlns:pkg="http://schemas.microsoft.com/office/2006/xmlPackage"
                     xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"
                     xmlns:m="http://schemas.openxmlformats.org/officeDocument/2006/math"
                     xmlns:custom="urn:custom" custom:attribute="kept">
          <pkg:part pkg:name="/_rels/.rels" pkg:contentType="application/vnd.openxmlformats-package.relationships+xml">
            <pkg:xmlData><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
              <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml" />
            </Relationships></pkg:xmlData>
          </pkg:part>
          <pkg:part pkg:name="/word/document.xml" pkg:contentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml">
            <pkg:xmlData><w:document custom:attribute="document"><w:body>
              <w:p><w:pPr><w:pStyle w:val="Heading1"/><w:jc w:val="center"/><w:numPr><w:ilvl w:val="0"/><w:numId w:val="1"/></w:numPr></w:pPr><w:r><w:t>original</w:t></w:r></w:p>
              <w:sectPr><w:pgSz w:w="11906" w:h="16838"/></w:sectPr>
            </w:body></w:document></pkg:xmlData>
          </pkg:part>
          <pkg:part pkg:name="/word/styles.xml" pkg:contentType="application/vnd.openxmlformats-officedocument.wordprocessingml.styles+xml">
            <pkg:xmlData><w:styles><w:style w:type="paragraph" w:styleId="Heading1"><w:name w:val="heading 1"/></w:style></w:styles></pkg:xmlData>
          </pkg:part>
          <pkg:part pkg:name="/word/numbering.xml" pkg:contentType="application/vnd.openxmlformats-officedocument.wordprocessingml.numbering+xml">
            <pkg:xmlData><w:numbering><w:abstractNum w:abstractNumId="0"><w:lvl w:ilvl="0"><w:start w:val="1"/><w:numFmt w:val="decimal"/><w:lvlText w:val="%1."/></w:lvl></w:abstractNum><w:num w:numId="1"><w:abstractNumId w:val="0"/></w:num></w:numbering></pkg:xmlData>
          </pkg:part>
        </pkg:package>
        """);

    private static XElement Body(XElement package) => package.Elements(Pkg + "part")
        .Single(part => (string?)part.Attribute(Pkg + "name") == "/word/document.xml")
        .Element(Pkg + "xmlData")!.Element(W + "document")!.Element(W + "body")!;

    [Theory]
    [InlineData(false)]
    [InlineData(true)]
    public void PreservesPackageAndParagraphPropertiesExceptSectionBreak(bool sectionBreak)
    {
        var package = Package();
        var properties = Body(package).Element(W + "p")!.Element(W + "pPr")!;
        var expectedProperties = new XElement(properties);
        if (sectionBreak) properties.Add(new XElement(W + "sectPr", new XElement(W + "type", new XAttribute(W + "val", "nextPage"))));
        var paragraph = OmmlConverter.Convert(new LatexInput(@"\textbf{bold}\textit{x y}", MathMode.Inline));
        var expectedParagraph = new XElement(W + "p", expectedProperties, paragraph.Elements());
        paragraph.AddFirst(new XElement(W + "pPr", new XElement(W + "jc", new XAttribute(W + "val", "right"))));
        var before = new XElement(paragraph);

        var actual = XElement.Parse(FlatOpcPackage.Create(paragraph, package.ToString()));

        Assert.True(XNode.DeepEquals(expectedParagraph, Assert.Single(Body(actual).Elements())));
        var expectedPackage = new XElement(package);
        Body(expectedPackage).ReplaceNodes(expectedParagraph);
        Assert.True(XNode.DeepEquals(expectedPackage, actual));
        Assert.Null(paragraph.Parent);
        Assert.True(XNode.DeepEquals(before, paragraph));
    }

    [Fact]
    public void UsesOnlyFirstParagraphPropertiesAndReplacesAllBodyChildren()
    {
        var package = Package();
        var body = Body(package);
        body.Element(W + "p")!.Element(W + "pPr")!.Remove();
        body.Add(new XElement(W + "p", new XElement(W + "pPr", new XElement(W + "jc", new XAttribute(W + "val", "right")))));
        var paragraph = OmmlConverter.Convert(new LatexInput("x", MathMode.Inline));

        var actual = XElement.Parse(FlatOpcPackage.Create(paragraph, package.ToString()));

        Assert.True(XNode.DeepEquals(paragraph, Assert.Single(Body(actual).Elements())));
    }

    [Fact]
    public void RejectsNullArguments()
    {
        Assert.Throws<ArgumentNullException>(() => FlatOpcPackage.Create(null!, Package().ToString()));
        Assert.Throws<ArgumentNullException>(() => FlatOpcPackage.Create(new XElement(W + "p"), null!));
    }

    [Theory]
    [InlineData("invalidXml")]
    [InlineData("missingDocument")]
    [InlineData("missingBody")]
    public void RejectsInvalidPackages(string scenario)
    {
        var package = Package();
        if (scenario == "missingDocument")
            package.Elements(Pkg + "part").Single(part => (string?)part.Attribute(Pkg + "name") == "/word/document.xml").Remove();
        if (scenario == "missingBody") Body(package).Remove();

        Assert.Throws<ArgumentException>(() => FlatOpcPackage.Create(new XElement(W + "p"), scenario == "invalidXml" ? "x" : package.ToString()));
    }
}
