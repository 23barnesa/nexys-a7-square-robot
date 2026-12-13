# MouseLogic | Nexys A7-100T
Extract the entire ZIP into a short local folder and open MouseLogic.xpr with Vivado 2024.2. No other project files are required. The synthesis top is MouseLogic. The simulation top is tb_escape (Run All), which tests command decisions only. The five other benches cover the sensor subsystem. To regenerate the project from scratch, copy rtl, sim, constraints and create.tcl to a new folder and source create.tcl in Vivado.

## Board
Keep SW0 off on startup. BTNC resets the sensors. After arming with SW0 allow 1.2 seconds. LED8 through LED11 indicate front, right, rear and left failures respectively. This includes timeouts that navigation can use as open routes. Raise wheels for initial checks.
JB trigger/echo pairs are 1/2 front, 3/4 right, 7/8 rear and 9/10 left. Keep external echo dividers. JD1/2/3 are IN1/IN2/ENA (right), JD7/8/9 are IN3/IN4/ENB (left). The combined XDC includes the 100 MHz clock, LED and display pins, and quad SPI settings.

## Integration and changes for Steven
The sensor sources include timeout reporting. Original sensor benches are retained. sensor_board_top remains for its original bench. SensorEscape100T reuses the scanner, reset, closest selector and display. escape_control selects a route. sensor_command_encoder converts it to SpeedIn and TurnIn. MouseLogic connects them to the original motor Top and gates both PWM enables with permit. No square demo is needed.

## Steering update
See CHANGES.md for the subsequent timeout update.

Trigger at 25 cm and release above 31 cm. Confirm a route for 50 ms before moving. For a front obstacle, prefer the clearer side with 40 cm or more. Keep a pending turn if both sides are within 5 cm of each other. For a side obstacle prefer the opposite turn. For a rear obstacle prefer forward. A front or side timeout with ECHO low counts as an open route. Other invalid routes are excluded. With no qualifying route the car waits.

Only a front obstacle can initiate reverse, when neither side qualifies and rear clearance is at least 50 cm. Reverse ends within 400 ms or earlier if the rear reports 40 cm or less or the front or rear reading fails. A new reverse requires 200 ms of clear front readings or a reset. Forward travel stops at 25 cm or on loss of its sensor. No periodic drive pause.
LED14 lights when the enabled motor outputs command opposite directions, LED15 indicates straight drive in either direction. Neither measures wheel motion. A 90 degree request lasts 150 ms, followed by 850 ms for the motor controller to finish and 200 ms to rescan. A single side dropout during rotation does not interrupt a latched turn. Timed turns cannot guarantee clearance through the entire arc. Disable SW0 to interrupt.
Add tests/tb_priority.vhd as a VHDL 2008 simulation source and run tb_priority for the six direct movement tests. The sensor trace uses a scaled clock for simulation only.



