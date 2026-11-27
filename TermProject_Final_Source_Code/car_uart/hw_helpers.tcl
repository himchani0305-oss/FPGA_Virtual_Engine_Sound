proc ev_open_board {} {
    open_hw
    connect_hw_server -url localhost:3121
    set expected {localhost:3121/xilinx_tcf/Digilent/210292BB323CA}
    set targets [get_hw_targets -quiet]
    if {[llength $targets]!=1 || [lindex $targets 0] ne $expected} {error "Unexpected JTAG board"}
    current_hw_target $expected
    set_property PARAM.FREQUENCY 3000000 [current_hw_target]
    open_hw_target
    set devices [get_hw_devices -quiet]
    if {[llength $devices]!=1} {error "Expected exactly one FPGA"}
    set dev [lindex $devices 0]
    if {[get_property PART $dev] ne "xc7a100t"} {error "Unexpected FPGA"}
    current_hw_device $dev
    set_property PROBES.FILE {} $dev
    set_property FULL_PROBES.FILE {} $dev
    return $dev
}
proc ev_flash_object {dev} {
    # The installed Vivado table also aliases the S25FL127S to this driver.
    set part [lindex [get_cfgmem_parts -quiet -filter {NAME == "s25fl128sxxxxxx0-spi-x1_x2_x4"}] 0]
    if {$part eq {}} {error "Supported 128-Mbit flash driver not found"}
    set mem [create_hw_cfgmem -hw_device $dev $part]
    set_property PROGRAM.UNUSED_PIN_TERMINATION pull-none $mem
    return $mem
}
proc ev_spi_bridge {dev} {
    create_hw_bitstream -hw_device $dev [get_property PROGRAM.HW_CFGMEM_BITFILE $dev]
    program_hw_devices $dev
}
proc ev_close_board {} {
    close_hw_target
    disconnect_hw_server
    close_hw
}
