## =============================================================================
## Arty A7-35T (xc7a35ticsg324-1L) - Scrambler/Descrambler PRBS-7 v2
## Top: prbs_top
## =============================================================================

## Clock 100 MHz
set_property -dict { PACKAGE_PIN E3  IOSTANDARD LVCMOS33 } [get_ports { clk }]
create_clock -add -name sys_clk_pin -period 10.00 -waveform {0 5} [get_ports { clk }]

## Switches: SW0 reset, SW1 data, SW2 mode (0 additive / 1 self-sync), SW3 fast
set_property -dict { PACKAGE_PIN A8  IOSTANDARD LVCMOS33 } [get_ports { sw[0] }]
set_property -dict { PACKAGE_PIN C11 IOSTANDARD LVCMOS33 } [get_ports { sw[1] }]
set_property -dict { PACKAGE_PIN C10 IOSTANDARD LVCMOS33 } [get_ports { sw[2] }]
set_property -dict { PACKAGE_PIN A10 IOSTANDARD LVCMOS33 } [get_ports { sw[3] }]

## Buttons: BTN0 inject error, BTN1 bit slip, BTN2 resync
set_property -dict { PACKAGE_PIN D9  IOSTANDARD LVCMOS33 } [get_ports { btn[0] }]
set_property -dict { PACKAGE_PIN C9  IOSTANDARD LVCMOS33 } [get_ports { btn[1] }]
set_property -dict { PACKAGE_PIN B9  IOSTANDARD LVCMOS33 } [get_ports { btn[2] }]

## LEDs: LD4..LD7 (led[0..3]) - channel, recovered, error, bit beat
set_property -dict { PACKAGE_PIN H5  IOSTANDARD LVCMOS33 } [get_ports { led[0] }]
set_property -dict { PACKAGE_PIN J5  IOSTANDARD LVCMOS33 } [get_ports { led[1] }]
set_property -dict { PACKAGE_PIN T9  IOSTANDARD LVCMOS33 } [get_ports { led[2] }]
set_property -dict { PACKAGE_PIN T10 IOSTANDARD LVCMOS33 } [get_ports { led[3] }]

## Switch/nut nhan la bat dong bo (da co bo dong bo 2 tang + ASYNC_REG),
## LED khong co yeu cau thoi gian -> khai bao false path de het TIMING-18
set_false_path -from [get_ports { sw[*] btn[*] }]
set_false_path -to   [get_ports { led[*] }]

## Bank cau hinh 3.3 V (het canh bao DRC CFGBVS-1)
set_property CFGBVS VCCO        [current_design]
set_property CONFIG_VOLTAGE 3.3 [current_design]
