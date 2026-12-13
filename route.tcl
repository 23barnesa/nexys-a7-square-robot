set root [file normalize [file dirname [info script]]]
cd $root
create_project -in_memory -part xc7a100tcsg324-1
set_property target_language VHDL [current_project]
foreach unit {reg counter distance_unit_ctrl distance_unit_datapath distance_unit sensor_scanner_ctrl sensor_system_datapath sensor_system reset_conditioner closest_selector x7segb8 sevenseg_closest sensor_board_top sensor_command_encoder escape_control SensorEscape100T ClkDv SpeedReg TurnReg SpeedDecode TurnDecode MoveCmd PWMFlicker Top MouseLogic} {
    read_vhdl -vhdl2008 rtl/$unit.vhd
}
read_xdc constraints/MouseLogic.xdc
synth_design -top MouseLogic -part xc7a100tcsg324-1
opt_design
place_design
phys_opt_design
route_design
report_timing_summary -max_paths 5 -file timing.rpt
report_utilization -file util.rpt
report_drc -file drc.rpt
if {[get_property SLACK [get_timing_paths -delay_type max -max_paths 1]] < 0 || [get_property SLACK [get_timing_paths -delay_type min -max_paths 1]] < 0} {error "Negative slack"}
write_bitstream -force -bin_file MouseReviewed.bit
puts "ROUTE_OK"
