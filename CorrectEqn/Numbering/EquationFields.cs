using CorrectEqn.Core;
using CorrectEqn.Core.Numbering;
using System;
using System.Collections.Generic;
using System.Linq;
using System.Xml.Linq;
using Word = Microsoft.Office.Interop.Word;

namespace CorrectEqn.Numbering;

internal static class EquationFields
{
    internal static bool HasAutomaticNumber(XElement paragraph)
    {
        var w = OpenXmlNamespaces.WordprocessingML;
        return paragraph.Descendants(w + "instrText").Any();
    }

    internal static void UpdateEquationNumbers(Word.Document document)
    {
        foreach (Word.Field field in document.StoryRanges[Word.WdStoryType.wdMainTextStory].Fields)
        {
            if (IsEquationSequence(field) && field.Code.OMaths.Count > 0)
            {
                field.Update();
            }
        }
        foreach (var (field, _) in References(document)) field.Update();
    }

    internal static IEnumerable<(Word.Field Field, string Label)> References(Word.Document document)
    {
        foreach (var story in Stories(document))
            foreach (Word.Field field in story.Fields)
                if (field.Type == Word.WdFieldType.wdFieldRef && ReferenceLabel(field.Code.Text) is { } label)
                    yield return (field, label);
    }

    internal static IEnumerable<Word.Range> Stories(Word.Document document)
    {
        foreach (Word.Range first in document.StoryRanges)
            for (var story = first; story is not null; story = story.NextStoryRange)
                yield return story;
    }

    internal static bool IsEquationSequence(Word.Field field) =>
        field.Type == Word.WdFieldType.wdFieldSequence && field.Code.Text == EquationFieldCodes.Sequence;

    private const string ReferenceCodeStart = " REF ";
    private const string ReferenceCodeEnd = @" \h \* CHARFORMAT ";

    internal static string ReferenceCode(string bookmarkName) => ReferenceCodeStart + bookmarkName + ReferenceCodeEnd;

    internal static string ReferenceLabel(string code)
    {
        if (code.Length <= ReferenceCodeStart.Length + ReferenceCodeEnd.Length
            || !code.StartsWith(ReferenceCodeStart, StringComparison.Ordinal)
            || !code.EndsWith(ReferenceCodeEnd, StringComparison.Ordinal)) return null;
        var name = code.Substring(ReferenceCodeStart.Length, code.Length - ReferenceCodeStart.Length - ReferenceCodeEnd.Length);
        return EquationLabels.LabelOf(name);
    }
}
