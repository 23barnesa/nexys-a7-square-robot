set root [file normalize [file dirname [info script]]]
if {[file exists [file join $root MouseLogic.xpr]]} {
    open_project [file join $root MouseLogic.xpr]
} else {
    create_project MouseLogic $root -part xc7a100tcsg324-1
    set_property target_language VHDL [current_project]
    set_property source_mgmt_mode None [current_project]
    foreach unit {reg counter distance_unit_ctrl distance_unit_datapath distance_unit sensor_scanner_ctrl sensor_system_datapath sensor_system reset_conditioner closest_selector x7segb8 sevenseg_closest sensor_board_top sensor_command_encoder escape_control SensorEscape100T ClkDv SpeedReg TurnReg SpeedDecode TurnDecode MoveCmd PWMFlicker Top ble_uart ble_link ble_telemetry ble_debug_link MouseLogic} {
        add_files -norecurse [file join $root rtl $unit.vhd]
    }
    add_files -fileset sim_1 -norecurse [glob -directory [file join $root sim] *.vhd]
    add_files -fileset constrs_1 -norecurse [glob -directory [file join $root constraints] *.xdc]
    set_property file_type {VHDL 2008} [get_files -of_objects [get_filesets {sources_1 sim_1}] -filter {NAME =~ *.vhd}]
    set_property top MouseLogic [get_filesets sources_1]
    set_property top tb_escape [get_filesets sim_1]


}

