set work {C:/Users/user/EV_Engine_Sound7/car_uart}
source [file join $work hw_helpers.tcl]
set dev [ev_open_board]
boot_hw_device -timeout 15 $dev
refresh_hw_device -update_hw_probes false $dev
set id [get_property REGISTER.USR_ACCESS $dev]
if {[scan $id %x n]!=1 || $n!=0x26111607} {error "Wrong speed/brake image: $id"}
if {[get_property REGISTER.CONFIG_STATUS.BIT14_DONE_PIN $dev] ne "1"} {error "DONE not asserted"}
foreach p {
 REGISTER.CONFIG_STATUS.BIT00_CRC_ERROR
 REGISTER.CONFIG_STATUS.BIT15_IDCODE_ERROR
 REGISTER.BOOT_STATUS.BIT01_0_FALLBACK
} {if {[get_property $p $dev] ne "0"} {error "Boot status error: $p"}}
puts "SPEED_BRAKE_FLASH_BOOT_ID=$id"
puts "SPEED_BRAKE_PERSISTENT_UPDATE_COMPLETE"
ev_close_board
