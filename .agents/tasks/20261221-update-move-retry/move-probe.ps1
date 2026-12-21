$root = Join-Path ([IO.Path]::GetTempPath()) ("move-probe-" + [Guid]::NewGuid().ToString('N'))
function Show($label, [scriptblock]$action) {
  try { & $action; "$label : OK" }
  catch { $e = $_.Exception; while ($e.InnerException -and $e -is [Management.Automation.MethodInvocationException]) { $e = $e.InnerException }
          "{0} : {1} 0x{2:X8} {3}" -f $label, $e.GetType().Name, $e.HResult, $e.Message }
}
foreach ($share in 'Read', 'ReadWrite', 'Delete', 'ReadWriteDelete') {
  $a = Join-Path $root "a"; $b = Join-Path $root "b"
  New-Item -ItemType Directory -Force (Join-Path $a "sub") | Out-Null
  [IO.File]::WriteAllText((Join-Path $a "sub\x.txt"), "x")
  $mode = if ($share -eq 'ReadWriteDelete') { [IO.FileShare]'ReadWrite, Delete' } else { [IO.FileShare]$share }
  $h = [IO.File]::Open((Join-Path $a "sub\x.txt"), 'Open', 'Read', $mode)
  Show "share=$share move" { [IO.Directory]::Move($a, $b) }
  Show "share=$share delete" { [IO.Directory]::Delete($a, $true) }
  $h.Dispose()
  if (Test-Path $a) { Show "share=$share move after release" { [IO.Directory]::Move($a, $b) } }
  Remove-Item -Recurse -Force $root
}
New-Item -ItemType Directory -Force (Join-Path $root "a"), (Join-Path $root "b") | Out-Null
Show "dest exists" { [IO.Directory]::Move((Join-Path $root "a"), (Join-Path $root "b")) }
Show "source missing" { [IO.Directory]::Move((Join-Path $root "zz"), (Join-Path $root "c")) }
Remove-Item -Recurse -Force $root
