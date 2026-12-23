# Minimal SDC for ledtest design

# Main clock
create_clock -name clk -period 10.000 [get_ports clk]
create_clock -name rgmii_clk -period 8.000 [get_ports rgmii_rxc]

# PLL generated clocks
derive_pll_clocks

# Asynchronous signals - false paths
set_false_path -from [get_ports rst]
set_false_path -from [get_ports uart_rx_pin]
set_false_path -to [get_ports uart_tx_pin]
set_false_path -to [get_ports led]
set_false_path -to [get_ports uart_led_xor]

# Synchronization register timing exception
set_false_path -from [get_registers *uart_rx_pin_d1*] -to [get_registers *uart_rx_pin_d2*]





############################
# 2. RX Path (PHY -> FPGA)
############################

# RGMII DDR input timing
# Assuming PHY provides internal delay (RGMII-ID)

##set_input_delay -clock rgmii_rxc -max 2.0 \
##    [get_ports {rgmii_rxd[*] rgmii_rx_ctl}]

##set_input_delay -clock rgmii_rxc -min -2.0 \
##    [get_ports {rgmii_rxd[*] rgmii_rx_ctl}]


############################
# 5. Optional: IO register packing (recommended)
############################

# Encourage Quartus to keep registers in IO cells
#set_instance_assignment -name FAST_INPUT_REGISTER ON -to rgmii_rxd[*]
#set_instance_assignment -name FAST_INPUT_REGISTER ON -to rgmii_rx_ctl
#
#set_instance_assignment -name FAST_OUTPUT_REGISTER ON -to rgmii_txd[*]
#set_instance_assignment -name FAST_OUTPUT_REGISTER ON -to rgmii_tx_ctl