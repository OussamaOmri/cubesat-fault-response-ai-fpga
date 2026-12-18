# Usage: powershell -File build.ps1 <project folder name>   e.g. blink
param([Parameter(Mandatory)][string]$Project, [string[]]$Extra = @(), [switch]$Libc, [switch]$Brain)
. "$PSScriptRoot\tools.ps1"
Set-Location $PSScriptRoot
New-Item -ItemType Directory -Force build | Out-Null
if ($Brain) { $Libc = $true; $Extra += @("../../brain/frame.c", "../../brain/features.c", "../../brain/model_gbt.c", "../../brain/assess_map.c") }
$srcs = @("startup.c") + $Extra + @(Get-ChildItem $Project -Filter *.c | ForEach-Object { "$Project/$($_.Name)" })
$flags = @('-mcpu=cortex-m3', '-mthumb', '-Os', '-g', '-Wall', '-Wextra', '-ffreestanding',
           '-I', '../../brain', '-ffunction-sections', '-fdata-sections', '-T', 'link.ld', '-Wl,--gc-sections', "-Wl,-Map=build/$Project.map")
if ($Libc) { $flags += @('-nostartfiles', '--specs=nano.specs', '--specs=nosys.specs') } else { $flags += '-nostdlib' }
$libs = if ($Libc) { @('-lm') } else { @() }
$all = @($flags) + @("-o", "build/$Project.elf") + @($srcs) + @($libs)
& $gcc @all
if ($LASTEXITCODE) { Write-Host "BUILD FAILED"; exit 1 }
& "$bin\arm-none-eabi-size.exe" "build/$Project.elf"
Write-Host "BUILD OK: build/$Project.elf"
