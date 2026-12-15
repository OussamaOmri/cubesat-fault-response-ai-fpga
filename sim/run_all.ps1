# Runs every testbench in tb/ and prints a PASS/FAIL table. Exits 1 if any test fails.
$root = Split-Path $PSScriptRoot -Parent
Set-Location $root
$failed = 0
Write-Host "| testbench | result |"
Write-Host "|---|---|"
foreach ($f in Get-ChildItem tb -Filter tb_*.vhd | Sort-Object Name) {
  $name = $f.BaseName -replace '^tb_', ''
  if ($name -eq 'brain_replay') { continue }   # needs generated frames: run sim/run_replay.ps1
  $stop = if ($name -eq 'defaults') { '2500ms' } else { '100ms' }   # defaults runs the real 50 ms / 500 ms timeouts
  $out = powershell -File sim/run.ps1 -Tb $name -Stop $stop | Out-String
  if ($out -match 'RESULT: PASS') { Write-Host "| $name | PASS |" } else { Write-Host "| $name | FAIL |"; $failed++ }
}
if ($failed -gt 0) { Write-Host "$failed testbench(es) failed"; exit 1 }
