# Finds the ARM compiler and STM32CubeProgrammer that come with STM32CubeIDE (used by build.ps1 and flash.ps1).
$ide = "C:\ST\STM32CubeIDE_2.3.0"
$script:gcc = Get-ChildItem $ide -Recurse -Filter "arm-none-eabi-gcc.exe" -ErrorAction SilentlyContinue | Select-Object -First 1 -ExpandProperty FullName
$script:bin = Split-Path $script:gcc
$script:prog = Get-ChildItem $ide -Recurse -Filter "STM32_Programmer_CLI.exe" -ErrorAction SilentlyContinue | Select-Object -First 1 -ExpandProperty FullName
if (-not $script:gcc -or -not $script:prog) { throw "ARM gcc or STM32_Programmer_CLI not found under $ide" }
