# Full software-in-the-loop run: C brain -> frames -> VHDL muscle -> check -> STATUS frames back to the C parser -> demo page.
# Needs ml/check_c_equiv.py to have run once (it builds ml/out/proba_c.bin).
$root = Split-Path $PSScriptRoot -Parent
Set-Location $root
python ml/make_replay.py; if ($LASTEXITCODE) { exit 1 }
powershell -File sim/run.ps1 -Tb brain_replay -Stop 300ms | Select-Object -Last 3; if ($LASTEXITCODE) { exit 1 }
python ml/check_replay.py; if ($LASTEXITCODE) { exit 1 }
python ml/make_status_frames.py; if ($LASTEXITCODE) { exit 1 }
$w = ($root -replace '\\','/') -replace '^([A-Za-z]):','/mnt/$1'
$w = $w.Substring(0,5) + $w.Substring(5,1).ToLower() + $w.Substring(6)
wsl -d Ubuntu-24.04 -- bash -c "make -s -C $w/brain test_frame 2>/dev/null; $w/brain/test_frame $w/sim/replay_status_frames.hex"; if ($LASTEXITCODE) { exit 1 }
python ml/make_demo.py
