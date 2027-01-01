using System;
using System.Linq;
using System.Reflection;
using System.Windows.Forms;

// Runs inside Word (TestAutomation.Run): shows a modal form owned by Word's window, as the LaTeX Editor is, and calls
// the add-in's InsertFromEditor from the form's Shown event, then closes the form.
public static class ModalProbe
{
    public static string Run(object application, string text)
    {
        try { return RunCore(application, text); }
        catch (Exception exception) { return "PROBE ERROR: " + exception; }
    }

    static string RunCore(object application, string text)
    {
        var flags = BindingFlags.NonPublic | BindingFlags.Public | BindingFlags.Static | BindingFlags.Instance;
        var addin = AppDomain.CurrentDomain.GetAssemblies().First(a => a.GetName().Name == "CorrectEqn");
        var core = AppDomain.CurrentDomain.GetAssemblies().First(a => a.GetName().Name == "CorrectEqn.Core");
        var macrosType = core.GetType("CorrectEqn.Core.Latex.LatexMacros", true);
        var property = macrosType.GetProperty("Empty", flags);
        var macros = property != null ? property.GetValue(null, null) : macrosType.GetField("Empty", flags).GetValue(null);
        var conditions = addin.GetType("CorrectEqn.Conversion.EditorConditions", true).GetConstructors(flags)[0].Invoke(new[] { (object)false, macros });
        var insert = addin.GetType("CorrectEqn.Conversion.LatexSelectionConverter", true).GetMethod("InsertFromEditor", flags);
        var window = application.GetType().InvokeMember("ActiveWindow", BindingFlags.GetProperty, null, application, null);
        var hwnd = (int)window.GetType().InvokeMember("Hwnd", BindingFlags.GetProperty, null, window, null);
        var owner = new NativeWindow();
        owner.AssignHandle(new IntPtr(hwnd));
        string result = "not run";
        try
        {
            using (var form = new Form { ShowInTaskbar = false, Width = 240, Height = 120, Text = "ModalProbe" })
            {
                form.Shown += (sender, e) =>
                {
                    try
                    {
                        var documents = application.GetType().InvokeMember("Documents", BindingFlags.GetProperty, null, application, null);
                        var before = documents.GetType().InvokeMember("Count", BindingFlags.GetProperty, null, documents, null);
                        var inserted = insert.Invoke(null, new[] { application, text, false, conditions });
                        var after = documents.GetType().InvokeMember("Count", BindingFlags.GetProperty, null, documents, null);
                        result = "result=" + inserted + " documents before=" + before + " after=" + after;
                    }
                    catch (Exception exception) { result = "THROWN: " + (exception.InnerException ?? exception).Message; }
                    form.Close();
                };
                form.ShowDialog(owner);
            }
        }
        finally { owner.ReleaseHandle(); }
        return result;
    }
}
