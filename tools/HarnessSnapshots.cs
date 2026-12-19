using System;
using System.Collections.Generic;
using System.Globalization;
using Word = Microsoft.Office.Interop.Word;

namespace CorrectEqnHarness
{
    // Compiled by Windows PowerShell 5.1 at harness startup. Keep this file compatible with C# 5.
    public static class Snapshots
    {
        private static void VisitStories(Word.Document document, Action<Word.Range, int> visit)
        {
            foreach (Word.Range first in document.StoryRanges)
            {
                int index = 1;
                for (var story = first; story != null; story = story.NextStoryRange)
                    visit(story, index++);
            }
        }

        public static object[] AllStories(object document)
        {
            var pairs = new List<object>();
            VisitStories((Word.Document)document, (story, index) =>
            {
                pairs.Add(string.Format(CultureInfo.InvariantCulture, "{0}.{1}", (int)story.StoryType, index));
                pairs.Add(story.Text);
            });
            return pairs.ToArray();
        }

        public static string References(object document)
        {
            var references = new List<string>();
            VisitStories((Word.Document)document, (story, index) =>
            {
                foreach (Word.Field field in story.Fields)
                    if (field.Type == Word.WdFieldType.wdFieldRef)
                        references.Add(field.Code.Text + "=" + field.Result.Text);
            });
            return string.Join(" | ", references);
        }

        public static string TrackedSnapshot(object document)
        {
            var doc = (Word.Document)document;
            Word.Range story;
            if (doc.Footnotes.Count == 0)
            {
                story = doc.Content;
            }
            else
            {
                story = doc.Footnotes[1].Range.Duplicate;
                story.Expand(Word.WdUnits.wdStory);
            }

            var culture = CultureInfo.InvariantCulture;
            var math = new List<string>();
            foreach (Word.OMath equation in story.OMaths)
                math.Add(string.Format(culture, "{0}:{1}", (int)equation.Type, equation.Range.Text));

            var fields = new List<string>();
            foreach (Word.Field field in story.Fields)
                fields.Add(string.Format(culture, "{0}:{1}:{2}", (int)field.Type, field.Code.Text, field.Result.Text));

            var marks = new List<string>();
            foreach (Word.Bookmark mark in doc.Bookmarks)
            {
                var range = mark.Range;
                marks.Add(string.Format(culture, "{0}:{1}-{2}", mark.Name, range.Start, range.End));
            }

            var revisions = new List<string>();
            foreach (Word.Revision revision in story.Revisions)
            {
                var range = revision.Range;
                revisions.Add(string.Format(culture, "{0}:{1}:{2:yyyyMMddHHmm}:{3}-{4}:{5}",
                    (int)revision.Type, revision.Author, revision.Date, range.Start, range.End, range.Text));
            }

            return string.Join("|", doc.Content.Text, story.Text, story.Paragraphs.Count.ToString(culture),
                string.Join(" ", math), string.Join(" ", fields), string.Join(" ", marks), string.Join(" ", revisions));
        }
    }
}
