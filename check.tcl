# Vivado Tcl, run independently of the active project.
set lab [file dirname [file normalize [info script]]]
set olddir [pwd]
cd $lab
set bin [file join $::env(XILINX_VIVADO) bin]
set files {}
foreach unit {reg counter distance_unit_ctrl distance_unit_datapath distance_unit sensor_scanner_ctrl sensor_system_datapath sensor_system reset_conditioner closest_selector x7segb8 sevenseg_closest sensor_board_top sensor_command_encoder escape_control SensorEscape100T ClkDv SpeedReg TurnReg SpeedDecode TurnDecode MoveCmd PWMFlicker Top MouseLogic} {
    lappend files rtl/$unit.vhd
}
set failed {}
set todo {tb_escape tb_motor100 tb_mouse_turn tb_class_components tb_board_helpers tb_sensor_system tb_sensor_board_top tb_distance_unit}
if {[info exists only]} {set todo $only; unset only}
set rc [catch {
    exec [file join $bin xvhdl.bat] --2008 {*}$files {*}[glob sim/*.vhd] > compile.txt 2>@1
    foreach test $todo {
        puts "Running $test"
        set sim_rc [catch {exec [file join $bin xelab.bat] work.$test -s $test -R > $test.txt 2>@1} sim_msg]
        set fh [open $test.txt r]; set log [read $fh]; close $fh
        if {$sim_rc || [regexp {Failure:|Fatal:|ERROR:} $log] || ![regexp {PASS} $log]} {
            lappend failed $test
        }
    }
} msg]
cd $olddir
if {$rc || [llength $failed]} {error "Check failed: $failed $msg"}
puts "PASS all selected tests"
