# Usage: powershell -File build.ps1 <project folder name>   e.g. blink
param([Parameter(Mandatory)][string]$Project, [string[]]$Extra = @())
. "$PSScriptRoot\tools.ps1"
Set-Location $PSScriptRoot
New-Item -ItemType Directory -Force build | Out-Null
$srcs = @("startup.c") + $Extra + @(Get-ChildItem $Project -Filter *.c | ForEach-Object { "$Project/$($_.Name)" })
$flags = @('-mcpu=cortex-m3', '-mthumb', '-Os', '-g', '-Wall', '-Wextra', '-ffreestanding', '-nostdlib',
           '-I', '../../brain', '-ffunction-sections', '-fdata-sections', '-T', 'link.ld', '-Wl,--gc-sections', "-Wl,-Map=build/$Project.map")
& $gcc @flags -o "build/$Project.elf" @srcs
if ($LASTEXITCODE) { Write-Host "BUILD FAILED"; exit 1 }
& "$bin\arm-none-eabi-size.exe" "build/$Project.elf"
Write-Host "BUILD OK: build/$Project.elf"
