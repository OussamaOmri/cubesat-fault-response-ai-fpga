# Usage: powershell -File flash.ps1 <project folder name>   (writes the program to the board and restarts it)
param([Parameter(Mandatory)][string]$Project)
. "$PSScriptRoot\tools.ps1"
Set-Location $PSScriptRoot
& $prog -c port=SWD -w build/$Project.elf -v -rst
if ($LASTEXITCODE) { Write-Host "FLASH FAILED"; exit 1 }
Write-Host "FLASHED $Project"
