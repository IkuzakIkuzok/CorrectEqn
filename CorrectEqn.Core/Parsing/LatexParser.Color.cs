using CorrectEqn.Core.Latex;
using System.Collections.Generic;
using System.Linq;
using System.Xml.Linq;
using static CorrectEqn.Core.Omml;

namespace CorrectEqn.Core.Parsing;

internal sealed partial class LatexParser
{
    private void ColorDeclaration()
    {
        var position = this.index;
        recorder?.Begin(StructureRecorder.Kind.Item, position);
        var token = Take();
        var (model, values, detail) = ColorSpecification(token);
        recorder?.End(this.index);
        this.activeColor = ResolveColor(model, values, detail, token, position) ?? this.activeColor;
    }

    private (string? Model, string Values, string Detail) ColorSpecification(string token)
    {
        Skip();
        var start = this.index;
        string? model = null;
        if (Peek() == "[")
        {
            Take();
            var modelStart = this.index;
            while (this.index < this.limit && this.source[this.index] != ']') this.index++;
            if (this.index == this.limit) throw Error(LatexErrorKind.UnbalancedGroup);
            model = this.source.Substring(modelStart, this.index - modelStart);
            this.index++;
            recorder?.Raw(start, this.index);
        }
        var values = RawGroup(token);
        return (model, values, this.source.Substring(start, this.index - start));
    }

    private string? ResolveColor(string? model, string values, string detail, string token, int position)
    {
        var color = LatexColor.Parse(model, values);
        if (color is not null) return color;
        if (approximations is null) throw Error(LatexErrorKind.UnsupportedColor, position, detail);
        this.parserApproximations.Add((position, token));
        return null;
    }

    private List<XElement> TextColor(string token, int position)
    {
        var (model, values, detail) = ColorSpecification(token);
        var savedColor = this.activeColor;
        this.activeColor = null;
        var content = Argument(token);
        this.activeColor = savedColor;
        ApplyColor(content, ResolveColor(model, values, detail, token, position));
        return content;
    }

    private static void ApplyColor(IEnumerable<XElement> content, string? color)
    {
        if (color is null) return;
        foreach (var element in content.SelectMany(node => node.DescendantsAndSelf()))
        {
            if (element.Annotation<EquationNumber>() is not null) continue;
            if (element.Name == M + "r") SetRunColor(element, color);
            else if (element.Name.Namespace == M && element.Name.LocalName is
                "acc" or "bar" or "borderBox" or "box" or "d" or "eqArr" or "f" or "func" or "groupChr" or
                "limLow" or "limUpp" or "m" or "nary" or "phant" or "rad" or "sPre" or "sSub" or "sSubSup" or "sSup")
            {
                var name = M + (element.Name.LocalName + "Pr");
                var properties = element.Element(name);
                if (properties is null)
                {
                    properties = new XElement(name);
                    element.AddFirst(properties);
                }
                var control = properties.Element(M + "ctrlPr");
                if (control is null)
                {
                    control = E("ctrlPr");
                    properties.Add(control);
                }
                SetRunColor(control, color);
            }
        }
    }

    private static void SetRunColor(XElement element, string color)
    {
        var properties = element.Element(W + "rPr");
        if (properties is null)
        {
            properties = new XElement(W + "rPr");
            var mathProperties = element.Element(M + "rPr");
            if (mathProperties is null) element.AddFirst(properties);
            else mathProperties.AddAfterSelf(properties);
        }
        if (properties.Element(W + "color") is null)
            properties.Add(new XElement(W + "color", new XAttribute(W + "val", color)));
    }
}
