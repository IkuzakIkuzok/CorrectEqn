#if TEST_AUTOMATION
using System;
using System.Reflection;
using System.Runtime.InteropServices;
using CorrectEqn.Conversion;
using CorrectEqn.UI;
using Word = Microsoft.Office.Interop.Word;

namespace CorrectEqn.Diagnostics;

// Test-only entry for tools/harness/ConversionHarness.ps1. Compiled only with -p:EnableTestAutomation=true; never in a release.
[ComVisible(true)]
[InterfaceType(ComInterfaceType.InterfaceIsDual)]
public interface ITestAutomation
{
    string AssemblyPath { get; }
    string ModuleVersionId { get; }
    void UseLanguage(string language);
    void Convert();
    bool Paste(string text);
    object Run(string assemblyPath, string typeName, string methodName, object[] arguments);
    void RecordMessages(string answerEventName);
    string[] TakeMessages();
}

[ComVisible(true)]
[ClassInterface(ClassInterfaceType.None)]
public sealed class TestAutomation : StandardOleMarshalObject, ITestAutomation
{
    private readonly Word.Application application;

    internal TestAutomation(Word.Application application)
    {
        this.application = application;
    }

    // VSTO loads a shadow copy. CodeBase identifies the original DLL.
    public string AssemblyPath => new Uri(typeof(TestAutomation).Assembly.CodeBase).LocalPath;

    public string ModuleVersionId => typeof(TestAutomation).Assembly.ManifestModule.ModuleVersionId.ToString("D");

    public void UseLanguage(string language) => UiStrings.UseForTests(language switch
    {
        "en" => false,
        "ja" => true,
        _ => throw new ArgumentException("Expected 'en' or 'ja'.", nameof(language)),
    });

    public void Convert() => LatexSelectionConverter.Convert(this.application);

    public bool Paste(string text) => LatexSelectionConverter.Paste(this.application, text);

    public void RecordMessages(string answerEventName) => MessageRecorder.Start(answerEventName);

    public string[] TakeMessages() => MessageRecorder.Take();

    public object Run(string assemblyPath, string typeName, string methodName, object[] arguments)
    {
        var type = Assembly.LoadFrom(assemblyPath).GetType(typeName, true);
        var method = type.GetMethod(methodName, BindingFlags.Public | BindingFlags.Static)
            ?? throw new MissingMethodException(typeName, methodName);
        return method.Invoke(null, arguments);
    }
}
#endif
