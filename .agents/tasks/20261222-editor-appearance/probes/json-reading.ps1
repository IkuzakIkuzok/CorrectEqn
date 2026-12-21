# Probe: how DataContractJsonSerializer (Dictionary<string, object>, UseSimpleDictionaryFormat, as UpdateSettings
# reads update.json) reads the inputs an editor.json may hold: the type of each value, and which inputs throw.
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Runtime.Serialization
$out = New-Object System.Collections.Generic.List[string]
function Note([string]$line) { $out.Add($line); Write-Output $line }
$settings = New-Object System.Runtime.Serialization.Json.DataContractJsonSerializerSettings
$settings.UseSimpleDictionaryFormat = $true
$serializer = New-Object System.Runtime.Serialization.Json.DataContractJsonSerializer([System.Collections.Generic.Dictionary[string, object]], $settings)
$inputs = @(
    '{"fontSize": 11}', '{"fontSize": 11.5}', '{"fontSize": 1e1}', '{"fontSize": 12345678901}', '{"fontSize": "11"}',
    '{"fontSize": null}', '{"fontSize": true}', '{"fontFamily": "Consolas", "fontFamily": "Meiryo"}',
    '{"background": {"r": 1}}', '{"background": [1, 2]}', '{}', '[]', '"x"', '', '{', '{"a": 1,}', "{'a': 1}",
    '{"a": 1} x', ' {"a": 1} ', '{"fontFamily": "\u6E38\u30B4\u30B7\u30C3\u30AF"}', '{"FontSize": 11}')
foreach ($text in $inputs) {
    foreach ($bom in $false, $true) {
        $bytes = [Text.Encoding]::UTF8.GetBytes($text)
        if ($bom) { $bytes = [byte[]](0xEF, 0xBB, 0xBF) + $bytes }
        $stream = New-Object IO.MemoryStream(, $bytes)
        $result = try {
            $values = $serializer.ReadObject($stream)
            if ($null -eq $values) { 'null' } else {
                ($values.Keys | ForEach-Object { $v = $values[$_]; "$_=" + $(if ($null -eq $v) { 'null' } else { "$($v.GetType().Name):$v" }) }) -join '; '
            }
        } catch { "throws " + $_.Exception.InnerException.GetType().Name }
        Note ("[{0}]{1}: {2}" -f $text, $(if ($bom) { ' BOM' } else { '' }), $result)
    }
}
$out | Set-Content -Encoding utf8 (Join-Path $PSScriptRoot 'result-json-reading.txt')
