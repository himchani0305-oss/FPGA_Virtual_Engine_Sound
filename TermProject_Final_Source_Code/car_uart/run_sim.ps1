$ErrorActionPreference = 'Stop'
$evRoot = 'C:\Users\user\EV_Engine_Sound7'
$evBin = 'C:\Xilinx\Vivado\2018.3\bin'
$evSrc = Join-Path $evRoot 'EV_Engine_Sound7.srcs\sources_1\new'
$evSim = Join-Path $PSScriptRoot 'sim_speed'
New-Item -ItemType Directory -Path $evSim -Force | Out-Null
Set-Location -LiteralPath $evSim
$evSources = @('clk_ctrl.v','digit_font.v',
    'throttle_filter.v','vga_sync.v',
    'xadc_wrapper.v','rst_sync.v') | ForEach-Object { Join-Path $evSrc $_ }
$evSources += @('engine_audio_control.v','engine_sound.v','top_rpm_test2.v','uart_audio_tx.v','brake_input.v','vehicle_dynamics.v','cluster_font.v','cluster_gauge_filter.v','cluster_dashboard.v') | ForEach-Object { Join-Path $PSScriptRoot $_ }
$evSources += Join-Path $PSScriptRoot 'vehicle_dynamics_brake_reference.v'
& (Join-Path $evBin 'xvlog.bat') @evSources 'C:\Xilinx\Vivado\2018.3\data\verilog\src\glbl.v'
if ($LASTEXITCODE -ne 0) { throw 'Verilog compilation failed' }
& (Join-Path $evBin 'xvlog.bat') --sv (Join-Path $PSScriptRoot 'tb_vehicle_top.sv') (Join-Path $PSScriptRoot 'tb_vehicle_dynamics.sv') (Join-Path $PSScriptRoot 'tb_brake_reduction.sv')
if ($LASTEXITCODE -ne 0) { throw 'Testbench compilation failed' }
& (Join-Path $evBin 'xelab.bat') -L unisims_ver tb_brake_reduction glbl -s brake_reduction_sim
if ($LASTEXITCODE -ne 0) { throw 'Brake comparison elaboration failed' }
& (Join-Path $evBin 'xsim.bat') brake_reduction_sim -runall -log brake_reduction.log
if ($LASTEXITCODE -ne 0 -or !(Select-String -LiteralPath 'brake_reduction.log' -Pattern 'BRAKE_REDUCTION_20_PERCENT_PASSED' -Quiet)) {
    throw '20 percent brake reduction verification failed'
}
& (Join-Path $evBin 'xelab.bat') -L unisims_ver tb_vehicle_dynamics glbl -s vehicle_sim
if ($LASTEXITCODE -ne 0) { throw 'Vehicle elaboration failed' }
& (Join-Path $evBin 'xsim.bat') vehicle_sim -runall -log vehicle.log
if ($LASTEXITCODE -ne 0 -or !(Select-String -LiteralPath 'vehicle.log' -Pattern 'VEHICLE_DYNAMICS_TESTS_PASSED' -Quiet)) {
    throw 'Vehicle simulation did not pass'
}
& (Join-Path $evBin 'xelab.bat') -L unisims_ver tb_vehicle_top glbl -s car_vehicle_sim
if ($LASTEXITCODE -ne 0) { throw 'Simulation elaboration failed' }
& (Join-Path $evBin 'xsim.bat') car_vehicle_sim -runall -log simulation.log
if ($LASTEXITCODE -ne 0) { throw 'Simulation failed' }
if (!(Select-String -LiteralPath 'simulation.log' -Pattern 'TWO_MODES_ALL_TESTS_PASSED' -Quiet)) {
    throw 'Simulation did not report success'
}
if (!(Select-String -LiteralPath 'simulation.log' -Pattern 'UART_AUDIO_PCM_TESTS_PASSED' -Quiet)) {
    throw 'PCM transport simulation did not pass'
}
& (Join-Path $evBin 'xvlog.bat') --sv (Join-Path $PSScriptRoot 'tb_uart_audio.sv')
if ($LASTEXITCODE -ne 0) { throw 'UART test compilation failed' }
& (Join-Path $evBin 'xelab.bat') tb_uart_audio -s uart_serial_sim
if ($LASTEXITCODE -ne 0) { throw 'UART test elaboration failed' }
& (Join-Path $evBin 'xsim.bat') uart_serial_sim -runall -log uart_serial.log
if ($LASTEXITCODE -ne 0 -or !(Select-String -LiteralPath 'uart_serial.log' -Pattern 'UART_AUDIO_SERIAL_TESTS_PASSED' -Quiet)) {
    throw 'UART serial simulation did not pass'
}

