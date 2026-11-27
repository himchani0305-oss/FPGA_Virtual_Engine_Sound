$ErrorActionPreference='Stop'
$evBin='C:\Xilinx\Vivado\2018.3\bin'
$evSim=Join-Path $PSScriptRoot 'sim_liftoff'
New-Item -ItemType Directory -Path $evSim -Force | Out-Null
# Frozen pre-change audio is a test-only comparison model.
$evOld=[IO.File]::ReadAllText((Join-Path $PSScriptRoot 'backup_before_liftoff\engine_sound.v'))
$evOld=$evOld.Replace('module engine_sound #(','module engine_sound_before #(').Replace('module engine_body (','module engine_body_before (').Replace('engine_body u_legacy_body','engine_body_before u_legacy_body')
[IO.File]::WriteAllText((Join-Path $evSim 'engine_sound_before.v'),$evOld)
Set-Location -LiteralPath $evSim
& (Join-Path $evBin 'xvlog.bat') (Join-Path $PSScriptRoot 'engine_audio_control.v') (Join-Path $PSScriptRoot 'engine_sound.v') 'engine_sound_before.v' 'C:\Xilinx\Vivado\2018.3\data\verilog\src\glbl.v'
if($LASTEXITCODE -ne 0){throw 'Lift-off RTL compilation failed'}
& (Join-Path $evBin 'xvlog.bat') --sv (Join-Path $PSScriptRoot 'tb_liftoff_audio.sv')
if($LASTEXITCODE -ne 0){throw 'Lift-off test compilation failed'}
& (Join-Path $evBin 'xelab.bat') -L unisims_ver tb_liftoff_audio glbl -s liftoff_sim
if($LASTEXITCODE -ne 0){throw 'Lift-off elaboration failed'}
& (Join-Path $evBin 'xsim.bat') liftoff_sim -runall -log liftoff_audio.log
if($LASTEXITCODE -ne 0 -or !(Select-String -LiteralPath 'liftoff_audio.log' -Pattern '^LIFTOFF_AUDIO_TESTS_PASSED' -Quiet)){throw 'Lift-off verification did not pass'}
