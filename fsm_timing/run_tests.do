# Run from the repository root:
#   vsim -c -do "do fsm_timing/run_tests.do"
# Requires the unchanged B files in the sibling life_logic directory.
onerror {quit -code 1}
set here [file dirname [file normalize [info script]]]
set bdir [file join [file dirname $here] life_logic]
set simdir [file join $here .sim]
file mkdir $simdir
cd $simdir
if {![file isdirectory work]} {vlib work}
vmap work work
vlog -work work [file join $bdir life_cell.v] [file join $bdir life_row.v] [file join $here life_controller.v] [file join $here tb_life_controller.v]
vsim -voptargs=+acc -onfinish stop work.tb_life_controller
run -all
if {[examine -radix unsigned sim:/tb_life_controller/test_pass] != 1} {
    echo "TEST FAILED"
    quit -code 1
}
echo "TEST PASSED"
quit -code 0
