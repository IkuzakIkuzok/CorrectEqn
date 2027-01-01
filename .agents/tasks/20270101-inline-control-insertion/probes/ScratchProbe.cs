using System;
using System.Linq;
using System.Reflection;

// Runs inside Word (TestAutomation.Run) or in the harness process: sets the template that prototype 4 makes its
// scratch document from, and takes the prototype's report of the scratch's state.
public static class ScratchProbe
{
    const BindingFlags Flags = BindingFlags.NonPublic | BindingFlags.Public | BindingFlags.Static;

    static Type State()
    {
        var addin = AppDomain.CurrentDomain.GetAssemblies().First(a => a.GetName().Name == "CorrectEqn");
        return addin.GetType("CorrectEqn.Conversion.InsertionState", true);
    }

    public static string Set(string path)
    {
        State().GetField("ScratchTemplate", Flags).SetValue(null, path);
        return "ok";
    }

    public static string Take()
    {
        var field = State().GetField("ScratchReport", Flags);
        var value = (string)field.GetValue(null);
        field.SetValue(null, null);
        return value ?? "(none)";
    }
}
