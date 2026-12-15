param([Parameter(Mandatory)][string]$Tb, [string]$Vcd, [string]$Stop = "100ms")
# Imports every file in rtl/ plus tb/tb_<Tb>.vhd, builds with dependency order, runs, and requires TB_PASS.
$root = Split-Path $PSScriptRoot -Parent
Set-Location $root
New-Item -ItemType Directory -Force sim/work | Out-Null
$files = @(Get-ChildItem rtl -Filter *.vhd | ForEach-Object { "rtl/$($_.Name)" }) + @("tb/tb_$Tb.vhd")
$imp = cmd /c "ghdl -i --std=08 --workdir=sim/work $($files -join ' ') 2>&1" | Out-String
if ($LASTEXITCODE -ne 0) { Write-Host $imp; Write-Host "IMPORT FAILED"; exit 2 }
$mk = cmd /c "ghdl -m --std=08 --workdir=sim/work tb_$Tb 2>&1" | Out-String
if ($LASTEXITCODE -ne 0) { Write-Host $mk; Write-Host "BUILD FAILED"; exit 2 }
$vcdArg = if ($Vcd) { "--vcd=$Vcd" } else { "" }
$out = cmd /c "ghdl -r --std=08 --workdir=sim/work tb_$Tb --assert-level=error --stop-time=$Stop $vcdArg 2>&1" | Out-String
Write-Host $out
if ($LASTEXITCODE -ne 0 -or $out -notmatch 'TB_PASS') { Write-Host "RESULT: FAIL ($Tb)"; exit 1 }
Write-Host "RESULT: PASS ($Tb)"
