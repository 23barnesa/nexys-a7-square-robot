## Timeout update for Steven
- distance_unit.vhd now reports a deadline reached during echo wait or measurement separately from invalid pulses and pre-trigger faults.
- sensor_system_datapath.vhd stores that bit per direction with the existing result. sensor_system.vhd passes it through. The raw distance, has_reading and read_failed outputs retain their original meaning.
- SensorEscape100T.vhd qualifies a timeout once ECHO is low. Failed readings no longer display a stale closest distance. LED8 through LED11 still show unsuccessful attempts, including open-space timeouts.
- escape_control.vhd allows a timed-out front or side as a route even with no prior valid reading. A timeout cannot initiate movement on its own. Reverse still requires a measured rear distance of 50 cm or more and ends at 40 cm or after 400 ms. A timed turn can finish when the object disappears. No changes to the motor blocks, pins, speed or turn calibration.
- A disconnected or stuck-low echo line can look like open space. Test with wheels lifted first and check each sensor against a nearby target before driving.

## Movement state machine
- S4 and S5 now accept turns even at unchanged speed. NextState is combinational.
- S6 captures the direction and count on entry. S7 and S8 run for 73 ticks per 45 degrees. Return the turn count to zero before another request.
- SpeedDecode reads the current input directly. LED14 tracks enabled opposite motor directions.
- The sensor logic and pin assignments are unchanged.
