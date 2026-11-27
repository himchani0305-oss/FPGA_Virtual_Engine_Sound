$ErrorActionPreference='Stop'
$evRoot=Split-Path $PSScriptRoot -Parent
$evBin='C:\Xilinx\Vivado\2018.3\bin'
$evSrc=Join-Path $evRoot 'EV_Engine_Sound7.srcs\sources_1\new'
$evUi=Join-Path $PSScriptRoot 'ui_speed'
New-Item -ItemType Directory -Path $evUi -Force | Out-Null
Set-Location -LiteralPath $evUi
$evSources=@((Join-Path $evSrc 'digit_font.v'))
$evSources+=@('top_rpm_test2.v','cluster_font.v','cluster_gauge_filter.v','cluster_dashboard.v') | ForEach-Object { Join-Path $PSScriptRoot $_ }
& (Join-Path $evBin 'xvlog.bat') @evSources
if($LASTEXITCODE -ne 0){throw 'Display RTL compilation failed'}
& (Join-Path $evBin 'xvlog.bat') --sv (Join-Path $PSScriptRoot 'tb_speed_display.sv')
if($LASTEXITCODE -ne 0){throw 'Display test compilation failed'}
& (Join-Path $evBin 'xelab.bat') tb_speed_display -s speed_display_sim
if($LASTEXITCODE -ne 0){throw 'Display elaboration failed'}
& (Join-Path $evBin 'xsim.bat') speed_display_sim -runall -log speed_display.log
if($LASTEXITCODE -ne 0 -or !(Select-String -LiteralPath 'speed_display.log' -Pattern 'SPEED_DISPLAY_TESTS_PASSED' -Quiet)){
 throw 'Speed display simulation did not pass'
}
