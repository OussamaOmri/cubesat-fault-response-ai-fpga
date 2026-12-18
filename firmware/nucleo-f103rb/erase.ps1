# Erases the whole flash of the board, then reads the first flash word (an erased flash reads 0xFFFFFFFF).
. "$PSScriptRoot\tools.ps1"
& $prog -c port=SWD -e all
if ($LASTEXITCODE) { Write-Host "ERASE FAILED"; exit 1 }
& $prog -c port=SWD mode=HOTPLUG -r32 0x08000000 1 | Select-String "0x08000000 :" | ForEach-Object { $_.Line.Trim() }
Write-Host "ERASED: the LED should stay off and the first word should be FFFFFFFF"
