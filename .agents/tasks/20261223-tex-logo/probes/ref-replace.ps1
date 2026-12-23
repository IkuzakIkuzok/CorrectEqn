. (Join-Path $PSScriptRoot '..\..\..\..\tools\harness\ConversionHarness.ps1')
Start-ConversionHarness -Configuration Release
try {
  $flags = [Reflection.BindingFlags]'NonPublic,Public,Static,Instance'
  $addin = [AppDomain]::CurrentDomain.GetAssemblies() | Where-Object { $_.GetName().Name -eq 'CorrectEqn' } | Select-Object -First 1
  $ctor = $addin.GetType('CorrectEqn.Conversion.EditorConditions').GetConstructors($flags)[0]
  $insert = $addin.GetType('CorrectEqn.Conversion.LatexSelectionConverter').GetMethod('InsertFromEditor', $flags)
  $doc = $script:HarnessWord.Documents.Add()
  $doc.Content.Text = "\begin{equation}x\label{eq:a}\end{equation}`rsee `$b`$ here"
  $r = $doc.Paragraphs.Item(1).Range; $r.SetRange($r.Start, $r.End - 1); Write-Output "eq: $(Invoke-Conversion $r)"
  $p = $doc.Paragraphs.Item(2).Range; $t = $p.Text.IndexOf('$'); $r = $doc.Content.Duplicate; $r.SetRange($p.Start + $t, $p.Start + $t + 3); Write-Output "inline: $(Invoke-Conversion $r)"
  $m = $doc.Paragraphs.Item(2).Range.OMaths.Item(1); $m.Range.Select()
  $cond = $ctor.Invoke(@($false, [CorrectEqn.Core.Latex.LatexMacros]::Empty))
  $res = $insert.Invoke($null, [object[]]@($script:HarnessWord.psobject.BaseObject, '\ref{eq:a}', $true, $cond))
  $null = [CorrectEqnHarness.DialogWatcher]::WaitForSweep(5000); $msg = @([CorrectEqnHarness.DialogWatcher]::Take())
  $p = $doc.Paragraphs.Item(2).Range
  Write-Output "result $res messages [$($msg -join ' | ')]; paragraph 2 OMaths $($p.OMaths.Count) text [$($p.Text)]; fields $($p.Fields.Count)"
  foreach ($f in $p.Fields) { Write-Output "  field $($f.Type) [$($f.Code.Text)] result [$($f.Result.Text)] in math $($f.Result.OMaths.Count)" }
} catch { Write-Output "ERROR $($_.Exception.Message) line $($_.InvocationInfo.ScriptLineNumber)" } finally { Stop-ConversionHarness }
