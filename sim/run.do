# From this folder:  vsim -c -do run.do
onerror {quit -code 1 -f}
onbreak {resume}
if {![file exists work]} { vlib work }
vcom -quiet -2008 {*}[lsort [glob ../src/common/*.vhd ../src/uart/*.vhd ../src/traffic_light/*.vhd]] tb_uart_transmitter.vhd
vsim -quiet work.tb_uart_transmitter
run -all
quit -f
