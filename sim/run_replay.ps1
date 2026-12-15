# Full software-in-the-loop run: C brain -> frames -> VHDL muscle -> check. Needs ml/check_c_equiv.py to have run once.
$root = Split-Path $PSScriptRoot -Parent
Set-Location $root
python ml/make_replay.py; if ($LASTEXITCODE) { exit 1 }
powershell -File sim/run.ps1 -Tb brain_replay -Stop 300ms | Select-Object -Last 3; if ($LASTEXITCODE) { exit 1 }
python ml/check_replay.py; exit $LASTEXITCODE
python ml/make_demo.py
