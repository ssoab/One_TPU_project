open_hw
connect_hw_server
open_hw_target
current_hw_device [lindex [get_hw_devices] 0]
set_property PROGRAM.FILE {./bit_stream/system_pro.bit} [current_hw_device]
program_hw_device [current_hw_device]
close_hw
exit