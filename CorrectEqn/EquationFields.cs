using CorrectEqn.Core;
using System;
using System.Linq;
using System.Xml.Linq;
using Word = Microsoft.Office.Interop.Word;

namespace CorrectEqn;

internal static class EquationFields
{
    internal static bool HasAutomaticNumber(XElement paragraph)
    {
        var w = OpenXmlNamespaces.WordprocessingML;
        return paragraph.Descendants(w + "instrText").Any();
    }

    internal static void UpdateEquationNumbers(Word.Document document, XElement paragraph)
    {
        if (!HasAutomaticNumber(paragraph)) return;
        foreach (Word.Field field in document.StoryRanges[Word.WdStoryType.wdMainTextStory].Fields)
        {
            if (IsEquationSequence(field) && field.Code.OMaths.Count > 0)
            {
                field.Update();
            }
        }
        foreach (Word.Range first in document.StoryRanges)
        {
            for (var story = first; story is not null; story = story.NextStoryRange)
            {
                foreach (Word.Field field in story.Fields)
                    if (field.Type == Word.WdFieldType.wdFieldRef && IsReferenceCode(field.Code.Text)) field.Update();
            }
        }
    }

    internal static bool IsEquationSequence(Word.Field field) =>
        field.Type == Word.WdFieldType.wdFieldSequence && field.Code.Text == EquationFieldCodes.Sequence;

    private const string ReferenceCodeStart = " REF ";
    private const string ReferenceCodeEnd = @" \h \* CHARFORMAT ";

    internal static string ReferenceCode(string bookmarkName) => ReferenceCodeStart + bookmarkName + ReferenceCodeEnd;

    private static bool IsReferenceCode(string code)
    {
        if (code.Length <= ReferenceCodeStart.Length + ReferenceCodeEnd.Length
            || !code.StartsWith(ReferenceCodeStart, StringComparison.Ordinal)
            || !code.EndsWith(ReferenceCodeEnd, StringComparison.Ordinal)) return false;
        var name = code.Substring(ReferenceCodeStart.Length, code.Length - ReferenceCodeStart.Length - ReferenceCodeEnd.Length);
        return EquationLabels.LabelOf(name) is not null;
    }
}
