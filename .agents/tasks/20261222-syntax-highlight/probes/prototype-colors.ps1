# Probe (no Word; build with the uncommitted prototype of 20261222-syntax-highlight): the foreground of each character
# of the editor's text box after typing and a message pump, for the windows and dark appearances; the colour of a
# character typed before the posted refresh runs (after a caret move next to a command, and over a selected command);
# undo and redo; and the time from a typed character to the end of the refresh for long texts.
# Colours are printed as kinds: C command, E environment, S syntax, M comment, D default, other as hex.
param([string]$Dll = (Join-Path $PSScriptRoot '..\..\..\..\CorrectEqn\bin\Release\CorrectEqn.dll'),
    [string]$ResultFile = 'result-prototype-colors.txt')
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
. (Join-Path $PSScriptRoot 'tom-types.ps1')
$assembly = [Reflection.Assembly]::LoadFrom((Resolve-Path $Dll))
$null = [Reflection.Assembly]::LoadFrom((Join-Path (Split-Path (Resolve-Path $Dll)) 'CorrectEqn.Core.dll'))
$flags = [Reflection.BindingFlags]'NonPublic,Public,Static,Instance'
$appearanceType = $assembly.GetType('CorrectEqn.Editor.EditorAppearance', $true)
$boxType = $assembly.GetType('CorrectEqn.Editor.LatexTextBox', $true)
function New-Box([string]$json) {
    $settings = if ($json) { [CorrectEqn.Core.Editor.EditorAppearanceSettings]::Parse($json) } else { [CorrectEqn.Core.Editor.EditorAppearanceSettings]::Empty }
    $appearance = $appearanceType.GetMethod('From', $flags).Invoke($null, @($settings))
    $box = $boxType.GetConstructor($flags, $null, @($appearanceType), $null).Invoke(@($appearance))
    $box.CreateControl()
    return $box
}
function Pump { [Windows.Forms.Application]::DoEvents() }
$out = New-Object System.Collections.Generic.List[string]
function Note([string]$line) { $out.Add($line); Write-Output $line }
foreach ($case in @(@('windows', '', -9999997), @('dark', '{"foreground":"#D4D4D4","background":"#1E1E1E"}', 0xD4D4D4))) {
    $label, $json, $default = $case
    Note "=== appearance $label ==="
    $names = @{ 0xFF0000 = 'C'; 0x997F26 = 'E'; 0xDB00AF = 'S'; 0x008000 = 'M' }; $names[$default] = 'D'
    function Kinds($box) { [TomProbe]::Colors($box, $names) }

    $box = New-Box $json
    [TomProbe]::Type($box, '\begin{align*} a_1 & b^2 \\ $x$ \% % c')
    Pump
    Note "1 typed and pumped: $(Kinds $box)"
    $box.Select(6, 0); Pump
    [TomProbe]::Type($box, 'q')
    Note "2 caret after '\begin' (Select + pump), typed q before the refresh: $(Kinds $box)"
    Pump
    Note "3 pumped: $(Kinds $box)"
    $box.Select(0, 6)
    [TomProbe]::Type($box, 'r')
    Note "4 '\begin' selected and typed over by r before the refresh: $(Kinds $box)"
    Pump
    Note "5 pumped: $(Kinds $box)"
    [TomProbe]::Undo($box); Pump
    Note "6 undo, pumped: text [$($box.Text)] $(Kinds $box)"
    [TomProbe]::Redo($box); Pump
    Note "7 redo, pumped: text [$($box.Text)] $(Kinds $box)"
    $box.Dispose()

    foreach ($lines in 100, 400) {
        $box = New-Box $json
        $box.Text = (@(1..$lines | ForEach-Object { '\frac{a_1}{b^2} & x % c' }) -join "`n")
        Pump
        $times = foreach ($n in 1..5) {
            $box.Select(0, 0)
            $watch = [Diagnostics.Stopwatch]::StartNew()
            [TomProbe]::Type($box, 'y')
            Pump
            $watch.Elapsed.TotalMilliseconds
        }
        Note ("8 {0} chars: typed y at the start and pumped, ms {1}" -f $box.TextLength, (($times | ForEach-Object { '{0:N1}' -f $_ }) -join ', '))
        $box.Dispose()
    }
}
$out | Set-Content -Encoding utf8 (Join-Path $PSScriptRoot $ResultFile)
