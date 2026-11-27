# Validate the current cluster/speed/brake firmware before FPGA or flash programming.
set work {C:/Users/user/EV_Engine_Sound7/car_uart}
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

set mcs [file join $work out car_uart.mcs]
if {![file exists $mcs] || [file mtime $mcs]<[file mtime $bit]} {error {Flash image missing or stale}}
