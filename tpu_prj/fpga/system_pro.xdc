
# SYSCLK 200MHz
set_property IOSTANDARD LVDS [get_ports sys_clk_p]
set_property PACKAGE_PIN E19 [get_ports sys_clk_p]
set_property PACKAGE_PIN E18 [get_ports sys_clk_n]
set_property IOSTANDARD LVDS [get_ports sys_clk_n]

################################################################################
# USB-UART Bridge (Silicon Labs CP2103GM)
################################################################################

set_property PACKAGE_PIN AU36 [get_ports uart_rx]
set_property IOSTANDARD LVCMOS18 [get_ports uart_rx]
set_property PACKAGE_PIN AU33 [get_ports uart_tx]
set_property IOSTANDARD LVCMOS18 [get_ports uart_tx]

################################################################################
# GPIO
################################################################################

# LEDs
set_property PACKAGE_PIN AM39 [get_ports led_done]
set_property IOSTANDARD LVCMOS18 [get_ports led_done]

# DIP Switches
set_property PACKAGE_PIN AU38 [get_ports rst]
set_property IOSTANDARD LVCMOS18 [get_ports rst]

set_property PACKAGE_PIN AP40 [get_ports key_start]
set_property IOSTANDARD LVCMOS18 [get_ports key_start]
