# Decisions: 20261228-recorded-messages

- [Codex] Each `Messages` method checks the recorder at its top under `#if TEST_AUTOMATION`, so a normal build keeps the calls of main.
- [Codex] The harness adds the PowerShell recorder as a delegate created from the reflected `MessageRecorder.Take`, and the Word recorder as a script block calling `TakeMessages`.
- [Codex] The watcher keeps separate pending lists for messages and default buttons, sorted stably by time then source, so each `Take` call clears only its own list and records read before a failing source stay.
- [Codex] Desktop isolation, foreground polling and recorder assertions are embedded C# helpers, for Windows PowerShell 5.1.
