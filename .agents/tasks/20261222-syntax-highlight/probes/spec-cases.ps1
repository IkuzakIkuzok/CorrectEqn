# Probe (no Word; build with the uncommitted prototype, probes/prototype.diff.txt, with CR as a line end too): the
# spec's scan inputs (L cases) and the text-box steps of S4, S5, S6, S8 and S9, printed so the spec's expected values
# can be read from them.
param([string]$Dll = (Join-Path $PSScriptRoot '..\..\..\..\CorrectEqn\bin\Release\CorrectEqn.dll'),
    [string]$ResultFile = 'result-spec-cases.txt')
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
. (Join-Path $PSScriptRoot 'tom-types.ps1')
$assembly = [Reflection.Assembly]::LoadFrom((Resolve-Path $Dll))
$null = [Reflection.Assembly]::LoadFrom((Join-Path (Split-Path (Resolve-Path $Dll)) 'CorrectEqn.Core.dll'))
$flags = [Reflection.BindingFlags]'NonPublic,Public,Static,Instance'
$appearanceType = $assembly.GetType('CorrectEqn.Editor.EditorAppearance', $true)
$boxType = $assembly.GetType('CorrectEqn.Editor.LatexTextBox', $true)
$out = New-Object System.Collections.Generic.List[string]
function Note([string]$line) { $out.Add($line); Write-Output $line }
function Pump { [Windows.Forms.Application]::DoEvents() }
function New-Box {
    $appearance = $appearanceType.GetMethod('From', $flags).Invoke($null, @([CorrectEqn.Core.Editor.EditorAppearanceSettings]::Empty))
    $box = $boxType.GetConstructor($flags, $null, @($appearanceType), $null).Invoke(@($appearance))
    $box.CreateControl(); return $box
}
$names = @{ 0xFF0000 = 'C'; 0x997F26 = 'E'; 0xDB00AF = 'S'; 0x008000 = 'M'; -9999997 = 'D' }
$letters = @{ Command = 'C'; Environment = 'E'; Syntax = 'S'; Comment = 'M' }
function Spans([string]$text) {
    (@([CorrectEqn.Core.Editor.LatexHighlight]::Scan($text) | ForEach-Object { '{0} {1}+{2}' -f $letters["$($_.Kind)"], $_.Start, $_.Length }) -join ', ')
}
$bs = [char]92
$inputs = [ordered]@{
    L1 = "${bs}alpha2"; L2 = "$bs`$$bs&${bs}_$bs^$bs%$bs$bs"; L3 = 'a^b_c&d$e$'; L4 = "% x ${bs}alpha `$"
    L5 = "a%b`nc^"; L6 = "%a`rb^"; L7 = "${bs}begin{align*}x${bs}end{align*}"; L8 = "${bs}begin {pmatrix}"
    L9 = "${bs}begin{ali"; L10a = "${bs}begin{"; L10b = "${bs}begin"; L10c = "${bs}begin{1}"; L11 = "${bs}begin`n{a}"
    L12 = "${bs}beginx{a}"; L13 = "${bs}end{x y}"; L14a = "$bs"; L14b = "a$bs"; L14c = "$bs`nx"
    L15 = "$bs" + [char]::ConvertFromUtf32(0x1D465); L16 = "$bs x"; L17 = '$$'; L18a = '{}[]()#~'; L18b = ''
    L19 = "${bs}begin{align*} a_1 & b^2 $bs$bs `$x`$ $bs% % c"
}
foreach ($id in $inputs.Keys) { Note "$id [$($inputs[$id])]: $(Spans $inputs[$id])" }
Note ("S8 line colours: {0}" -f ([string]::Join('', @(Spans "${bs}frac{a_1}{b^2} & x % c"))))

$box = New-Box; $box.Text = $inputs.L19; Pump
Note "S1 $([TomProbe]::Colors($box, $names))"; $box.Dispose()

$box = New-Box; [TomProbe]::Type($box, "${bs}alpha x"); Pump
$box.Select(6, 0); Pump
[TomProbe]::Type($box, 'y'); Note "S4 caret at 6 (Select, pump), y before pump: $([TomProbe]::Colors($box, $names))"
Pump; Note "S4 after pump: $([TomProbe]::Colors($box, $names))"; $box.Dispose()

$box = New-Box; [TomProbe]::Type($box, "${bs}a"); Pump; [TomProbe]::Type($box, ' b'); Pump
[TomProbe]::Undo($box); Pump
$canRedo = [bool]$box.CanRedo
Note "S5 one undo: text [$($box.Text)] $([TomProbe]::Colors($box, $names)) canRedo $canRedo"
[TomProbe]::Redo($box); Pump
Note "S5 redo: text [$($box.Text)] $([TomProbe]::Colors($box, $names))"
[TomProbe]::Undo($box); [TomProbe]::Undo($box); Pump
Note "S5 two more undos: text [$($box.Text)]"; $box.Dispose()

$box = New-Box; [TomProbe]::Type($box, "${bs}a"); Pump
$script:changes = 0; $script:selections = 0
$box.add_TextChanged({ $script:changes++ }); $box.add_SelectionChanged({ $script:selections++ })
$box.Text = "${bs}b `$"
Note "S6 assignment: TextChanged $script:changes, SelectionChanged $script:selections"
$script:changes = 0; $script:selections = 0; Pump
Note "S6 pump: TextChanged $script:changes, SelectionChanged $script:selections; $([TomProbe]::Colors($box, $names))"; $box.Dispose()

$box = New-Box; $box.Text = (@(1..400 | ForEach-Object { "${bs}frac{a_1}{b^2} & x % c" }) -join "`n"); Pump
$times = foreach ($n in 1..20) {
    $box.Select(0, 0); $watch = [Diagnostics.Stopwatch]::StartNew(); [TomProbe]::Type($box, 'y'); Pump; $watch.Elapsed.TotalMilliseconds
}
$lastStart = $box.Text.LastIndexOf("`n") + 1
$doc = [TomProbe]::Doc($box)
$last = -join @(for ($i = $lastStart; $i -lt $box.TextLength; $i++) { $names[$doc.Range($i, $i + 1).Font.ForeColor] })
Note ("S8 ms {0}; last line {1}" -f (($times | ForEach-Object { '{0:N0}' -f $_ }) -join ' '), $last); $box.Dispose()

$box = New-Box; $box.Text = $inputs.L19; Pump; $box.Select(0, 6); [TomProbe]::Type($box, 'r'); Pump
Note "S9 $([TomProbe]::Colors($box, $names))"; $box.Dispose()
$out | Set-Content -Encoding utf8 (Join-Path $PSScriptRoot $ResultFile)
