# Decisions

- [Claude] Implemented directly instead of via Codex: ClickOnce publish and the installer cannot run in the Codex sandbox.
- [Claude] MSBuild is located with vswhere (latest Visual Studio with MSBuild) instead of a fixed path.
- [Claude] The application version is passed as -p:ApplicationVersion=<version>.0; CorrectEqn.csproj is unchanged (AutoIncrementApplicationRevision does not rewrite it on a command-line publish; verified).
- [Claude] Version parts are limited to 0-65535 (ClickOnce version limit); the script also re-checks that the working tree is clean after publishing.
- [Claude] install.cmd waits for setup.exe with `start "" /wait` and copies with robocopy /MIR /R:2 /W:1.
- [Claude] Added .gitattributes (`*.cmd text eol=crlf`) so batch files keep CRLF on every clone.
- [Claude] Verified that MSBuild Clean removes the built add-in's HKCU registration (documented for the development PC).
- [Claude] (after M1) install.cmd removes the mark of the web from its copy with Unblock-File; robocopy copies Zone.Identifier, and Office refused the marked, self-signed add-in ("certificate not trusted or not in a trusted location") without a prompt. Verified with marked fake packages; the extracted package itself is left as is.
