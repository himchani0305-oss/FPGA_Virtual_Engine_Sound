# Isolated non-project build: preserve the original .xpr and saved runs.
set ev_root {C:/Users/user/EV_Engine_Sound7}
set ev_work [file join $ev_root car_uart]
set ev_out [file join $ev_work out]
set ev_src [file join $ev_root EV_Engine_Sound7.srcs sources_1 new]
file mkdir $ev_out
create_project -in_memory -part xc7a100tcsg324-1
foreach ev_file {
    clk_ctrl.v digit_font.v
    throttle_filter.v vga_sync.v xadc_wrapper.v
    rst_sync.v
} {
    read_verilog [file join $ev_src $ev_file]
}
read_verilog [file join $ev_work engine_audio_control.v]
read_verilog [file join $ev_work engine_sound.v]
read_verilog [file join $ev_work top_rpm_test2.v]
read_verilog [file join $ev_work uart_audio_tx.v]
foreach f {brake_input.v vehicle_dynamics.v cluster_font.v cluster_gauge_filter.v cluster_dashboard.v} {read_verilog [file join $ev_work $f]}
# Use the existing generated XADC wrapper and its unchanged INIT parameters.
# This file instantiates the XADC primitive directly; no IP regeneration.
read_verilog [file join $ev_root EV_Engine_Sound7.srcs sources_1 ip xadc_wiz_0 xadc_wiz_0.v]
read_xdc [file join $ev_root EV_Engine_Sound7.srcs constrs_1 new xadc_test.xdc]
read_xdc [file join $ev_work config.xdc]
synth_design -top top_rpm_test2 -part xc7a100tcsg324-1
report_utilization -file [file join $ev_out utilization_synth.rpt]
opt_design
place_design
route_design
report_timing_summary -file [file join $ev_out timing_summary.rpt]
report_drc -file [file join $ev_out drc.rpt]
report_io -file [file join $ev_out io.rpt]
check_timing -verbose -file [file join $ev_out check_timing.rpt]
foreach ev_kind {max min} {
    set ev_paths [get_timing_paths -delay_type $ev_kind -max_paths 1]
    if {[llength $ev_paths] == 0} { error "No $ev_kind timing paths found" }
    set ev_slack [get_property SLACK [lindex $ev_paths 0]]
    puts "UART_AUDIO_${ev_kind}_SLACK=$ev_slack"
    if {$ev_slack < 0} { error "$ev_kind timing failed" }
}
foreach ev_violation [get_drc_violations -quiet] {
    if {[get_property SEVERITY $ev_violation] in {Error {Critical Warning}}} {
        error "Blocking DRC: $ev_violation"
    }
}
write_checkpoint -force [file join $ev_out car_uart_routed.dcp]
write_bitstream -force [file join $ev_out car_uart.bit]
write_cfgmem -force -format mcs -size 16 -interface SPIx4 \
    -loadbit [list up 0x00000000 [file join $ev_out car_uart.bit]] \
    [file join $ev_out car_uart.mcs]
puts "UART_AUDIO_BUILD_COMPLETE"

