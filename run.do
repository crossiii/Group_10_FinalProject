transcript on

if {[file exists work]} {
    vdel -lib work -all
}

vlib work
vlog button_pulse.v
vlog hex_decoder.v
vlog user_interface.v
vlog tb_user_interface.v

vsim work.tb_user_interface

add wave -r /*
run -all