param([string]$Port = 'COM4')
$ErrorActionPreference = 'Stop'
$compiler = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
$source = Join-Path $PSScriptRoot 'UartPlayer.cs'
$player = Join-Path $PSScriptRoot 'UartPlayer.exe'
if (!(Test-Path $player) -or (Get-Item $source).LastWriteTimeUtc -gt (Get-Item $player).LastWriteTimeUtc) {
    & $compiler /nologo /optimize+ /platform:x64 "/out:$player" $source
    if ($LASTEXITCODE -ne 0) { throw 'Player compilation failed' }
}
& $player $Port
if ($LASTEXITCODE -ne 0) { throw 'UART playback failed' }
