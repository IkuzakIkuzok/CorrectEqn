using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Globalization;
using Word = Microsoft.Office.Interop.Word;

namespace CorrectEqnProbe
{
    // Runs inside Word through the test automation entry, for tools/probes/Measure-ReferenceUpdate.ps1.
    // Compiled by Windows PowerShell 5.1; keep this file compatible with C# 5.
    public static class ReferenceCost
    {
        private const string CodeStart = " REF ";
        private const string CodeEnd = " \\h \\* CHARFORMAT ";

        public static string Code(string bookmark)
        {
            return CodeStart + bookmark + CodeEnd;
        }

        // Adds count references to target and count to other, one per paragraph in the main text, or spread over
        // the main text, ten footnotes, ten comments, the primary header and a text box. Returns "ms|codeForm".
        public static string Build(object documentObject, string layout, int count, string target, string other)
        {
            var document = (Word.Document)documentObject;
            var watch = Stopwatch.StartNew();
            var containers = new List<Func<Word.Range>>();
            containers.Add(() => document.StoryRanges[Word.WdStoryType.wdMainTextStory]);
            if (layout == "spread")
            {
                var main = document.StoryRanges[Word.WdStoryType.wdMainTextStory];
                for (int i = 1; i <= 10; i++)
                {
                    var anchor = End(main);
                    anchor.InsertAfter("Note " + i + ". ");
                    anchor.Collapse(Word.WdCollapseDirection.wdCollapseEnd);
                    document.Footnotes.Add(anchor, Type.Missing, "Footnote " + i + " ");
                    int footnote = i;
                    containers.Add(() => document.Footnotes[footnote].Range);
                }
                for (int i = 1; i <= 10; i++)
                {
                    var anchor = End(document.StoryRanges[Word.WdStoryType.wdMainTextStory]);
                    anchor.InsertAfter("Comment anchor " + i + ". ");
                    document.Comments.Add(anchor, "Comment " + i + " ");
                    int comment = i;
                    containers.Add(() => document.Comments[comment].Range);
                }
                document.Sections[1].Headers[Word.WdHeaderFooterIndex.wdHeaderFooterPrimary].Range.Text = "Header ";
                containers.Add(() => document.Sections[1].Headers[Word.WdHeaderFooterIndex.wdHeaderFooterPrimary].Range);
                var box = document.Shapes.AddTextbox(Microsoft.Office.Core.MsoTextOrientation.msoTextOrientationHorizontal, 300, 100, 200, 200,
                    document.Paragraphs[1].Range);
                box.TextFrame.TextRange.Text = "Box ";
                var boxName = box.Name;
                containers.Add(() => document.Shapes.Range(boxName).TextFrame.TextRange);
            }

            // The references are written as WordprocessingML with their results already in place and inserted with one
            // InsertXML per container: adding and updating them one by one through Fields takes minutes for thousands.
            var parts = new List<System.Text.StringBuilder>();
            for (int c = 0; c < containers.Count; c++) parts.Add(new System.Text.StringBuilder());
            for (int i = 0; i < 2 * count; i++)
            {
                var field = FieldXml(i % 2 == 0 ? Code(target) : Code(other), i % 2 == 0 ? "1" : "2");
                int c = i % containers.Count;
                if (c == 0) parts[0].Append("<w:p><w:r><w:t xml:space=\"preserve\">See </w:t></w:r>").Append(field).Append("</w:p>");
                else parts[c].Append("<w:r><w:t xml:space=\"preserve\"> see </w:t></w:r>").Append(field);
            }
            for (int c = 0; c < containers.Count; c++)
            {
                if (parts[c].Length == 0) continue;
                var body = c == 0 ? parts[c].ToString() : "<w:p>" + parts[c] + "</w:p>";
                Inside(containers[c]()).InsertXML(Package(body));
            }
            string form = null;
            foreach (Word.Field field in document.StoryRanges[Word.WdStoryType.wdMainTextStory].Fields)
                if (field.Type == Word.WdFieldType.wdFieldRef) { form = field.Code.Text + "=" + field.Result.Text; break; }
            return Ms(watch) + "|" + (form ?? "");
        }

        private static string FieldXml(string code, string result)
        {
            return "<w:r><w:fldChar w:fldCharType=\"begin\"/></w:r><w:r><w:instrText xml:space=\"preserve\">" + code
                + "</w:instrText></w:r><w:r><w:fldChar w:fldCharType=\"separate\"/></w:r><w:r><w:t>" + result
                + "</w:t></w:r><w:r><w:fldChar w:fldCharType=\"end\"/></w:r>";
        }

        // The Flat OPC package Range.InsertXML takes (as tools/harness/FlatOpc.ps1 builds it).
        private static string Package(string body)
        {
            return "<?xml version=\"1.0\" standalone=\"yes\"?><pkg:package xmlns:pkg=\"http://schemas.microsoft.com/office/2006/xmlPackage\">"
                + "<pkg:part pkg:name=\"/_rels/.rels\" pkg:contentType=\"application/vnd.openxmlformats-package.relationships+xml\"><pkg:xmlData>"
                + "<Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\"><Relationship Id=\"rId1\" "
                + "Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument\" Target=\"word/document.xml\"/>"
                + "</Relationships></pkg:xmlData></pkg:part><pkg:part pkg:name=\"/word/document.xml\" "
                + "pkg:contentType=\"application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml\"><pkg:xmlData>"
                + "<w:document xmlns:w=\"http://schemas.openxmlformats.org/wordprocessingml/2006/main\"><w:body>"
                + body + "</w:body></w:document></pkg:xmlData></pkg:part></pkg:package>";
        }

        // Updates every field of every story, then reports how many fields refer to bookmark and which results
        // they show: "ms|count|results".
        public static string UpdateAndCheck(object documentObject, string bookmark)
        {
            var document = (Word.Document)documentObject;
            var watch = Stopwatch.StartNew();
            foreach (Word.Range first in document.StoryRanges)
                for (var story = first; story != null; story = story.NextStoryRange)
                    story.Fields.Update();
            var ms = Ms(watch);
            int fields = 0;
            var results = new SortedSet<string>(StringComparer.Ordinal);
            var found = Find(document, Code(bookmark), ref fields);
            foreach (var field in found) results.Add("'" + field.Result.Text + "'");
            return ms + "|" + found.Count + "|" + string.Join(",", results);
        }

        // Adds count footnotes ("Footnote i ") anchored at the end of the main text.
        public static void Footnotes(object documentObject, int count)
        {
            var document = (Word.Document)documentObject;
            for (int i = 1; i <= count; i++)
            {
                var anchor = End(document.StoryRanges[Word.WdStoryType.wdMainTextStory]);
                anchor.InsertAfter("Note " + i + ". ");
                anchor.Collapse(Word.WdCollapseDirection.wdCollapseEnd);
                document.Footnotes.Add(anchor, Type.Missing, "Footnote " + i + " ");
            }
        }

        // Adds, at the end of every footnote, perNote references alternating between target and other: "xml" with one
        // InsertXML per footnote, "add" with Fields.Add, then the exact code and Field.Update() as the add-in does.
        public static string FootnoteReferences(object documentObject, string source, int perNote, string target, string other)
        {
            var document = (Word.Document)documentObject;
            var watch = Stopwatch.StartNew();
            for (int n = 1; n <= document.Footnotes.Count; n++)
            {
                if (source == "xml")
                {
                    var body = new System.Text.StringBuilder("<w:p>");
                    for (int i = 0; i < perNote; i++)
                        body.Append("<w:r><w:t xml:space=\"preserve\"> see </w:t></w:r>")
                            .Append(FieldXml(i % 2 == 0 ? Code(target) : Code(other), i % 2 == 0 ? "1" : "2"));
                    Inside(document.Footnotes[n].Range).InsertXML(Package(body.Append("</w:p>").ToString()));
                    continue;
                }
                for (int i = 0; i < perNote; i++)
                {
                    var at = End(document.Footnotes[n].Range);
                    at.InsertAfter(" see ");
                    at.Collapse(Word.WdCollapseDirection.wdCollapseEnd);
                    var code = i % 2 == 0 ? Code(target) : Code(other);
                    var field = document.Fields.Add(at, Word.WdFieldType.wdFieldEmpty, code.Trim(), false);
                    field.Code.Text = code;
                    field.Update();
                }
            }
            return Ms(watch);
        }

        // Where fields that refer to name are, by footnote: "n#j" for the j-th field (from 1) of footnote n, and
        // "story t" for fields outside footnotes.
        public static string FieldsReferring(object documentObject, string name)
        {
            var document = (Word.Document)documentObject;
            var places = new List<string>();
            for (int n = 1; n <= document.Footnotes.Count; n++)
            {
                int j = 0;
                foreach (Word.Field field in document.Footnotes[n].Range.Fields)
                {
                    j++;
                    if (field.Code.Text.Contains(name)) places.Add(n + "#" + j);
                }
            }
            foreach (Word.Range first in document.StoryRanges)
                for (var story = first; story != null; story = story.NextStoryRange)
                {
                    if (story.StoryType == Word.WdStoryType.wdFootnotesStory) continue;
                    foreach (Word.Field field in story.Fields)
                        if (field.Code.Text.Contains(name)) places.Add("story " + (int)story.StoryType);
                }
            return string.Join(" ", places.ToArray());
        }

        // Every field code of every footnote, as "n#j=code".
        public static string FootnoteCodes(object documentObject)
        {
            var document = (Word.Document)documentObject;
            var codes = new List<string>();
            for (int n = 1; n <= document.Footnotes.Count; n++)
            {
                int j = 0;
                foreach (Word.Field field in document.Footnotes[n].Range.Fields)
                    codes.Add(n + "#" + (++j) + "=" + field.Type + ":'" + field.Code.Text + "'");
            }
            return string.Join("\n", codes.ToArray());
        }

        // Times two ways to find tracked changes over the references to bookmark: one Revisions.Count per story
        // ("stories"), and one per reference over the field from its begin to its end character ("fields").
        // Returns "stories=ms (revisions) fields=ms (fields with revisions) of n".
        public static string RevisionCheck(object documentObject, string bookmark)
        {
            var document = (Word.Document)documentObject;
            var watch = Stopwatch.StartNew();
            int revisions = 0;
            foreach (Word.Range first in document.StoryRanges)
                for (var story = first; story != null; story = story.NextStoryRange)
                    revisions += story.Revisions.Count;
            var storiesMs = Ms(watch);
            int fields = 0;
            var found = Find(document, Code(bookmark), ref fields);
            watch = Stopwatch.StartNew();
            int withRevisions = 0;
            foreach (var field in found)
            {
                var extent = field.Code.Duplicate;
                extent.SetRange(field.Code.Start - 1, field.Result.End + 1);
                if (extent.Revisions.Count > 0) withRevisions++;
            }
            return string.Format(CultureInfo.InvariantCulture, "stories={0} ms ({1}) fields={2} ms ({3}) of {4}",
                storiesMs, revisions, Ms(watch), withRevisions, found.Count);
        }

        // With Track Changes on, types a word at the start of each of the first count paragraphs of the main text, then
        // times finding the references to bookmark that overlap a revision by comparing positions: the revisions of each
        // story that holds a reference, then each reference's begin and end. "ms (fields with revisions) of n".
        public static string RevisionOverlap(object documentObject, string bookmark, int count)
        {
            var document = (Word.Document)documentObject;
            document.TrackRevisions = true;
            for (int i = 1; i <= count; i++)
            {
                var at = document.Paragraphs[2 + 2 * i].Range;
                at.Collapse(Word.WdCollapseDirection.wdCollapseStart);
                at.InsertAfter("edit ");
            }
            document.TrackRevisions = false;
            var watch = Stopwatch.StartNew();
            int withRevisions = 0, total = 0;
            foreach (Word.Range first in document.StoryRanges)
                for (var story = first; story != null; story = story.NextStoryRange)
                {
                    var spans = new List<int[]>();
                    foreach (Word.Revision revision in story.Revisions)
                    {
                        var range = revision.Range;
                        spans.Add(new[] { range.Start, range.End });
                    }
                    foreach (Word.Field field in story.Fields)
                    {
                        if (field.Code.Text != Code(bookmark)) continue;
                        total++;
                        if (spans.Count == 0) continue;
                        int start = field.Code.Start - 1, end = field.Result.End + 1;
                        foreach (var span in spans)
                            if (span[0] < end && span[1] > start) { withRevisions++; break; }
                    }
                }
            return string.Format(CultureInfo.InvariantCulture, "{0} ms ({1}) of {2}, {3} revisions in the document",
                Ms(watch), withRevisions, total, document.Revisions.Count);
        }

        // The scan References() does: every story and its linked stories, every field, its code compared.
        public static string Scan(object documentObject, string bookmark)
        {
            var document = (Word.Document)documentObject;
            var watch = Stopwatch.StartNew();
            int fields = 0;
            var found = Find(document, Code(bookmark), ref fields);
            return Ms(watch) + "|" + found.Count + "|" + fields;
        }

        // Renames bookmark from to "to" and rewrites the references. mode: "each" updates every rewritten field,
        // "story" sets the codes and then calls Fields.Update once per story that holds one, "none" only sets the
        // codes. tracked turns Track
        // Changes on first. Everything is one custom undo record. Returns the phase times and a result check.
        public static string Rename(object documentObject, string from, string to, string mode, bool tracked)
        {
            var document = (Word.Document)documentObject;
            document.TrackRevisions = tracked;
            var application = document.Application;
            var total = Stopwatch.StartNew();
            application.UndoRecord.StartCustomRecord("Rename label");
            var phases = new List<string>();
            try
            {
                var watch = Stopwatch.StartNew();
                var oldRange = document.Bookmarks[from].Range;
                string before = oldRange.Text;
                document.Bookmarks.Add(to, oldRange);
                phases.Add("bookmarkAdd=" + Ms(watch));

                watch = Stopwatch.StartNew();
                int fields = 0;
                var storyOf = new List<int>();
                var storyRanges = new List<Word.Range>();
                var found = Find(document, Code(from), ref fields, storyOf, storyRanges);
                phases.Add("scan=" + Ms(watch));

                watch = Stopwatch.StartNew();
                var touched = new HashSet<int>();
                string resultBefore = found.Count > 0 ? found[0].Result.Text : "";
                for (int i = 0; i < found.Count; i++)
                {
                    var field = found[i];
                    field.Code.Text = Code(to);
                    if (mode == "each") field.Update();
                    else if (mode == "story") touched.Add(storyOf[i]);
                    if (i == 0) phases.Add("rewrite1=" + Ms(watch));
                    if (i == 9) phases.Add("rewrite10=" + Ms(watch));
                }
                phases.Add("rewriteAll=" + Ms(watch));
                if (mode == "story")
                {
                    watch = Stopwatch.StartNew();
                    foreach (var index in touched) storyRanges[index].Fields.Update();
                    phases.Add("storyUpdate=" + Ms(watch) + "(" + touched.Count + " stories)");
                }

                watch = Stopwatch.StartNew();
                document.Bookmarks[from].Delete();
                phases.Add("bookmarkDelete=" + Ms(watch));

                int after = 0;
                var renamed = Find(document, Code(to), ref after);
                var shown = new SortedSet<string>(StringComparer.Ordinal);
                foreach (var field in renamed) shown.Add("'" + field.Result.Text + "'");
                string resultAfter = string.Join(",", shown);
                phases.Add(string.Format(CultureInfo.InvariantCulture, "check={0}/{1} result '{2}'->{3} bookmark '{4}'->'{5}'",
                    renamed.Count, found.Count, resultBefore, resultAfter, before, document.Bookmarks[to].Range.Text));
                if (found.Count > 0 && renamed.Count == 0)
                {
                    // Report what a rewritten field reads as, e.g. with tracked changes in its code.
                    var first = found[0];
                    phases.Add(string.Format(CultureInfo.InvariantCulture, "firstCode='{0}' firstResult='{1}' revisions={2}",
                        first.Code.Text, first.Result.Text, document.Revisions.Count));
                }
            }
            finally
            {
                application.UndoRecord.EndCustomRecord();
            }
            phases.Insert(0, "total=" + Ms(total));
            return string.Join(" ", phases.ToArray());
        }

        // Undoes the custom record and checks that the old bookmark and references are back; also lists the story
        // types (WdStoryType) of fields that still refer to the new name.
        public static string Undo(object documentObject, string from, string to)
        {
            var document = (Word.Document)documentObject;
            var watch = Stopwatch.StartNew();
            document.Undo(1);
            var ms = Ms(watch);
            int fields = 0;
            var back = Find(document, Code(from), ref fields);
            var left = new List<string>();
            foreach (Word.Range first in document.StoryRanges)
                for (var story = first; story != null; story = story.NextStoryRange)
                    foreach (Word.Field field in story.Fields)
                        if (field.Code.Text.Contains(to)) left.Add(((int)story.StoryType).ToString(CultureInfo.InvariantCulture));
            return ms + "|" + back.Count + "|" + document.Bookmarks.Exists(from) + "|" + string.Join(",", left.ToArray());
        }

        private static List<Word.Field> Find(Word.Document document, string code, ref int fields)
        {
            return Find(document, code, ref fields, null, null);
        }

        // storyOf receives, for each field found, its index in stories, which receives every story visited.
        private static List<Word.Field> Find(Word.Document document, string code, ref int fields, List<int> storyOf, List<Word.Range> stories)
        {
            var found = new List<Word.Field>();
            foreach (Word.Range first in document.StoryRanges)
                for (var story = first; story != null; story = story.NextStoryRange)
                {
                    if (stories != null) stories.Add(story);
                    foreach (Word.Field field in story.Fields)
                    {
                        fields++;
                        if (field.Code.Text != code) continue;
                        found.Add(field);
                        if (storyOf != null) storyOf.Add(stories.Count - 1);
                    }
                }
            return found;
        }

        private static Word.Range End(Word.Range container)
        {
            var range = container.Duplicate;
            int end = range.End;
            if (end > range.Start && range.Characters.Last.Text == "\r") end--;
            range.SetRange(end, end);
            return range;
        }

        // A collapsed range at the end of a container's text that InsertXML keeps inside it. The end of a footnote's
        // or comment's range is also where the next one starts (and after the last one, outside every note), so
        // InsertXML there puts the content into the next note or outside them; one character earlier stays inside.
        private static Word.Range Inside(Word.Range container)
        {
            var range = End(container);
            if (range.End == container.End && range.Start > container.Start) range.SetRange(range.Start - 1, range.Start - 1);
            return range;
        }

        private static string Ms(Stopwatch watch)
        {
            return watch.Elapsed.TotalMilliseconds.ToString("F0", CultureInfo.InvariantCulture);
        }
    }
}
