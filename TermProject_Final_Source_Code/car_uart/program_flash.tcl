if {$argc!=1 || [lindex $argv 0] ne "SAVE_SPEED_BRAKE_TO_FLASH"} {
 error "Expected explicit persistent speed/brake update action"
}
set work {C:/Users/user/EV_Engine_Sound7/car_uart}
source [file join $work validate_speed_build.tcl]
source [file join $work hw_helpers.tcl]
set dev [ev_open_board]
refresh_hw_device -update_hw_probes false $dev
foreach {prop value} {
 {REGISTER.CONFIG_STATUS.BIT08_MODE_PIN_M[0]} 1
 {REGISTER.CONFIG_STATUS.BIT09_MODE_PIN_M[1]} 0
 {REGISTER.CONFIG_STATUS.BIT10_MODE_PIN_M[2]} 0
} {if {[get_property $prop $dev] ne $value} {error "JP1 is not in Master SPI mode"}}
set mem [ev_flash_object $dev]
set backup [file join $work backup_before_liftoff previous_flash.bin]
set_property PROGRAM.ERASE 0 $mem
set_property PROGRAM.CFG_PROGRAM 0 $mem
set_property PROGRAM.VERIFY 0 $mem
set_property PROGRAM.BLANK_CHECK 0 $mem
set_property PROGRAM.ADDRESS_RANGE entire_device $mem
ev_spi_bridge $dev
if {![file exists $backup]} {readback_hw_cfgmem -all -format bin -file $backup $mem}
if {[file size $backup]!=16777216} {error "Incomplete previous flash backup"}
puts "SPEED_BRAKE_PREVIOUS_FLASH_BACKED_UP"
set_property PROGRAM.ADDRESS_RANGE use_file $mem
if {[lsearch -exact [list_property $mem] PROGRAM.FILES]>=0} {
 set_property PROGRAM.FILES [list $mcs] $mem
} else {set_property PROGRAM.FILE $mcs $mem}
set_property PROGRAM.ERASE 1 $mem
set_property PROGRAM.BLANK_CHECK 1 $mem
set_property PROGRAM.CFG_PROGRAM 1 $mem
set_property PROGRAM.VERIFY 1 $mem
program_hw_cfgmem $mem
puts "SPEED_BRAKE_FLASH_PROGRAM_VERIFY_COMPLETE"
boot_hw_device -timeout 15 $dev
refresh_hw_device -update_hw_probes false $dev
set id [get_property REGISTER.USR_ACCESS $dev]
if {[scan $id %x n]!=1 || $n!=0x26111607} {error "Wrong design after flash boot: $id"}
if {[get_property REGISTER.CONFIG_STATUS.BIT14_DONE_PIN $dev] ne "1"} {error "DONE not asserted"}
foreach p {
 REGISTER.CONFIG_STATUS.BIT00_CRC_ERROR
 REGISTER.CONFIG_STATUS.BIT15_IDCODE_ERROR
 REGISTER.BOOT_STATUS.BIT01_0_FALLBACK
} {if {[get_property $p $dev] ne "0"} {error "Flash boot error: $p"}}
puts "SPEED_BRAKE_FLASH_BOOT_ID=$id"
puts "SPEED_BRAKE_PERSISTENT_UPDATE_COMPLETE"
ev_close_board
