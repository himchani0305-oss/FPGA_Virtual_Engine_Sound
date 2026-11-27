# Volatile FPGA programming only; leaves the existing QSPI boot image intact.
set work [file dirname [file normalize [info script]]]
set root [file dirname $work]
set bit [file join $work out car_uart.bit]
if {![file exists $bit]} {error "UART bitstream missing"}
foreach {path marker} [list build.log UART_AUDIO_BUILD_COMPLETE sim_speed/simulation.log VEHICLE_TOP_TESTS_PASSED sim_speed/uart_serial.log UART_AUDIO_SERIAL_TESTS_PASSED sim_speed/vehicle.log VEHICLE_DYNAMICS_TESTS_PASSED sim_speed/brake_reduction.log BRAKE_REDUCTION_20_PERCENT_PASSED ui_speed/speed_display.log SPEED_DISPLAY_TESTS_PASSED] {
    set h [open [file join $work $path] r];set data [read $h];close $h
    if {[string first $marker $data]<0} {error "Validation missing: $path"}
}
set h [open [file join $work sim_liftoff liftoff_audio.log] r];set data [read $h];close $h
if {[string first LIFTOFF_AUDIO_TESTS_PASSED $data]<0} {error "Lift-off audio validation missing"}
set h [open [file join $work ui_speed speed_display.log] r];set data [read $h];close $h
if {[string first CLUSTER_GAUGE_ANIMATION_PASSED $data]<0} {error "Gauge animation validation missing"}
foreach path {engine_audio_control.v engine_sound.v top_rpm_test2.v uart_audio_tx.v vehicle_dynamics.v brake_input.v cluster_font.v cluster_gauge_filter.v cluster_dashboard.v config.xdc build.tcl} {
    if {[file mtime [file join $work $path]]>[file mtime $bit]} {error "Rebuild needed: $path"}
}
foreach path {clk_ctrl.v digit_font.v throttle_filter.v vga_sync.v xadc_wrapper.v rst_sync.v} {
    if {[file mtime [file join $root EV_Engine_Sound7.srcs sources_1 new $path]]>[file mtime $bit]} {error "Shared source changed: $path"}
}
foreach path {cars_idle.mem cars_mid.mem cars_high.mem} {
    if {[file mtime [file join $root car_modes2 assets $path]]>[file mtime $bit]} {error "PCM changed: $path"}
}
if {[file mtime [file join $root EV_Engine_Sound7.srcs constrs_1 new xadc_test.xdc]]>[file mtime $bit]} {error "Pin constraints changed"}
if {[llength [info commands open_hw_manager]]} {open_hw_manager} else {open_hw}
connect_hw_server -url localhost:3121
set targets [get_hw_targets -quiet]
if {[llength $targets]!=1 || [lindex $targets 0] ne "localhost:3121/xilinx_tcf/Digilent/210292BB323CA"} {error "Unexpected board"}
current_hw_target [lindex $targets 0]
set_property PARAM.FREQUENCY 3000000 [current_hw_target]
open_hw_target
set devices [get_hw_devices -quiet]
if {[llength $devices]!=1} {error "Expected one FPGA"}
set device [lindex $devices 0]
if {[get_property PART $device] ne "xc7a100t"} {error "Unexpected FPGA"}
set_property PROBES.FILE {} $device
set_property FULL_PROBES.FILE {} $device
set_property PROGRAM.FILE $bit $device
program_hw_devices $device
refresh_hw_device -update_hw_probes false $device
set id [get_property REGISTER.USR_ACCESS $device]
if {[scan $id %x id_value]!=1 || $id_value!=0x26111607} {error "Unexpected running design: $id"}
if {[get_property REGISTER.CONFIG_STATUS.BIT14_DONE_PIN $device] ne "1"} {error "FPGA DONE did not assert"}
foreach prop {REGISTER.CONFIG_STATUS.BIT00_CRC_ERROR REGISTER.CONFIG_STATUS.BIT15_IDCODE_ERROR} {
    if {[get_property $prop $device] ne "0"} {error "FPGA configuration error: $prop"}
}
puts "UART_AUDIO_RUNNING_USR_ACCESS=$id"
puts "UART_AUDIO_PROGRAM_COMPLETE"
close_hw_target
disconnect_hw_server
if {[llength [info commands close_hw_manager]]} {close_hw_manager} else {close_hw}
