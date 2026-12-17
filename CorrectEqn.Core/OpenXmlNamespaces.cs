using System.Xml.Linq;

namespace CorrectEqn.Core;

/// <summary>Office Open XML namespaces used in converted output and read back by the add-in.</summary>
public static class OpenXmlNamespaces
{
    public static readonly XNamespace Math = "http://schemas.openxmlformats.org/officeDocument/2006/math";
    public static readonly XNamespace WordprocessingML = "http://schemas.openxmlformats.org/wordprocessingml/2006/main";
}
