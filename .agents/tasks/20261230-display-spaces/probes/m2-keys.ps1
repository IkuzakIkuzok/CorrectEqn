# Checks the keys of spec case M2 in a visible Word (task 20261230-display-spaces): turns the input mode off, types the text, selects \[x\], prints the text and the selection. Usage (Word closed): powershell -ExecutionPolicy Bypass -File <this>
$ErrorActionPreference = 'Stop'
Add-Type -Namespace M2 -Name Ime -MemberDefinition @'
[DllImport("imm32.dll")] public static extern System.IntPtr ImmGetDefaultIMEWnd(System.IntPtr hWnd);
[DllImport("user32.dll")] public static extern System.IntPtr SendMessage(System.IntPtr hWnd, int msg, System.IntPtr w, System.IntPtr l);
[DllImport("user32.dll")] public static extern System.IntPtr GetForegroundWindow();
'@
function Set-ImeOff { $ime = [M2.Ime]::ImmGetDefaultIMEWnd([M2.Ime]::GetForegroundWindow()); [void][M2.Ime]::SendMessage($ime, 0x283, [IntPtr]6, [IntPtr]0); "ime open now: $([M2.Ime]::SendMessage($ime, 0x283, [IntPtr]5, [IntPtr]0))" }
$word = New-Object -ComObject Word.Application
try {
    $word.Visible = $true
    $doc = $word.Documents.Add()
    $doc.TrackRevisions = $false
    $doc.Activate(); $word.Activate()
    Start-Sleep -Milliseconds 800
    $shell = New-Object -ComObject WScript.Shell
    [void]$shell.AppActivate($word.ActiveWindow.Caption)
    Start-Sleep -Milliseconds 500
    "fg=$([bool]$shell.AppActivate($word.ActiveWindow.Caption))"; Start-Sleep -Milliseconds 500; Set-ImeOff; Start-Sleep -Milliseconds 300; $shell.SendKeys('a{ENTER}  \{[}x\{]}  {ENTER}b'); Start-Sleep -Milliseconds 700
    $shell.SendKeys('{UP}{HOME}{RIGHT 2}+{RIGHT 5}'); Start-Sleep -Milliseconds 700
    $t = $doc.Content.Text -replace "`r", '<P>'
    "text=[$t] sel=$($word.Selection.Start)-$($word.Selection.End) selected=[$($word.Selection.Text)]"
    $doc.Close([ref]0)
}
finally { $word.Quit([ref]0); [void][Runtime.InteropServices.Marshal]::ReleaseComObject($word) }
