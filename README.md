# MouseLogic | Nexys A7-100T

The mouse treats a nearby or quickly approaching ultrasonic return as the cat. A wall, a hand and another robot can give the same return. The display reports the nearest successful reading. The controller considers all four directions, so the nearest number alone does not tell you which motor command is active.

## First test

Keep the wheels raised. Start with SW0 and SW1 off. Load the reviewed MouseReviewed.bit from the reviewed folder for a temporary FPGA test. The similarly named older files in MouseLogic.runs are from a different build until you regenerate them.

1. Turn SW2 on, then SW0 on. After about 1.2 seconds the controller can issue commands. SW2 lets the full control logic run with ENA and ENB held low. Keep other objects well away from the sensors during the single-target tests.
2. Hold a flat target 10 to 20 cm from one sensor at a time. The low LEDs identify the closest return. In preview, LEDs 4 through 7 show the actual checked motor command. Watch the first move because a turn is followed by a new scan and a straight move.
3. Lower SW0 before changing modes. To leave preview, lower both SW0 and SW2. Raising SW2 while armed inhibits the bridges and lowering it alone cannot restart them.
4. Keep the wheels raised. With SW1 on and SW0 on, compare each button against the table. Then lower SW0, turn SW1 off and raise SW0 to repeat the test in automatic mode. Leave SW0 off if any direction differs.

| Single nearby target | Sensor ID | First response with a clear exit | Preview LED | Manual equivalent | IN1 IN2 IN3 IN4 |
| --- | --- | --- | --- | --- | --- |
| Rear | 2 | Forward | 4 | BTNU | 1001 |
| Left | 3 | Right turn | 5 | BTNR | 0101 |
| Front | 0 | Reverse, measured rear at least 50 cm | 6 | BTND | 0110 |
| Right | 1 | Left turn | 7 | BTNL | 1010 |

SW0 arms both modes. SW1 selects manual mode. BTNC resets sensing and interrupts motion. Release all direction buttons for 20 ms before a manual test. One press runs for up to 768 ms or until released. Simultaneous buttons inhibit manual motion.

LEDs 0 through 3 show the nearest valid sensor. In normal mode LEDs 4 through 7 show valid current samples. LEDs 8 through 11 show failed attempts, including timeout. LED12 means a valid closest reading exists. LED13 means reverse, LED14 means turn and LED15 means straight drive or manual mode. In preview these describe the simulated movement with outputs inhibited.

## Escape rules

- Enter at 25 cm or closer. Two consecutive decreases of at least 3 cm also trigger below 40 cm. A stationary distant return alone does not activate the mouse. The normal release threshold is above 31 cm. Decisions must stay stable for about 50 ms before a new move.
- With a cat behind, run forward while the route remains open. A side threat normally calls for the opposite turn. With threats behind and beside the mouse, an open front takes priority. A short forward hold of up to 350 ms bridges gaps when other measurements are still valid.
- With a cat directly ahead and measured room behind, reverse once for up to 400 ms. Stop backing at 40 cm, on an invalid rear reading, or when the front threat clears. A new reverse requires 200 ms of measured front clearance or a reset/disarm. When both ends are blocked, prefer a clear side. When boxed in, stop.
- A 90 degree request uses 146 ticks at roughly 190 Hz, about 768 ms at full duty. The controller watches the actual digital turn command. It allows 100 ms for a start and 950 ms for completion. Disarm to recover from a missing or stuck acknowledgement. There is no physical angle or wheel feedback.
- After a completed turn, wait 35 ms to drain the old echo, then require four new attempts. Prefer forward with at least 40 cm or a qualified open timeout. Otherwise reverse only with at least 50 cm measured behind and reverse permitted. The initial command lasts up to 350 ms and can stop early for a blocked path. A persistent threat can extend forward travel. No usable escape means no straight move.
- The scanner pings one sensor at a time. It waits 4 ms between attempts and at least 61 ms before reusing the same sensor. Each attempt can take up to 30 ms. A full cycle depends on the echoes. A channel expires after 200 ms without an update. Equal successive distances count as separate observations.
- A single timeout is unknown. Two consecutive timeouts with ECHO returning low can count as an open front or side. A disconnected low input can look the same as empty space. A timeout alone never authorizes reversing. Losing all valid returns inhibits autonomous movement. Sensor latency, coasting and turns can still cause contact.

## Wiring and integration

JB trigger/echo pairs are 1/2 front, 3/4 right, 7/8 rear and 9/10 left. Keep the existing echo dividers. JD1/2/3 are IN1/IN2/ENA on the right. JD7/8/9 are IN3/IN4/ENB on the left. MouseLogic compensates for the left motor wiring once in both modes. The motor block Top uses internal direction codes before this compensation.

## Changes for Steven and Alec

- sensor_system_datapath and sensor_system now publish an update pulse per completed attempt. The distance measurement FSM and centimetre counters retain Steven's original conversion. SensorEscape100T qualifies timeouts and spaces pings. The display registers the selected reading before decimal conversion.
- escape_control tracks age and approach per sensor, checks the escape route during motion and uses turn feedback. SensorEscape100T passes direction out and takes turn_active back from MouseLogic. MouseLogic checks each motor pattern against the same constants used for the manual buttons. SW2 no longer inverts autonomous direction.
- Top, ClkDv, SpeedReg, TurnReg and MoveCmd now use the 100 MHz clock with a shared 190 Hz enable. The state names, turn tick count, speed encoding and PWM block are retained. Reset clears the movement state, registered inputs and pending turn.
- The old board image had 22 unclocked register pins, 37 unconstrained internal endpoints and a failing sensor-to-display path. Those findings do not establish that the old direction reports were caused by timing. Compare the preview and physical outputs using the table above.

## Reproduction

Open MouseLogic.xpr in Vivado 2024.2. Set tb_mouse_turn as the simulation top and Run All. Its default 1 us period scales the clock constants for a faster board-level simulation. Use 10 ns for hardware timing. tb_escape exercises the policy including all 16 combinations of near and clear. tb_motor100 checks Top at 100 MHz. The other five benches check the original component, sensor and display logic.

Run check.tcl in a separate Vivado batch session for the full test suite. Run route.tcl in a clean copy with rtl and constraints to reproduce the standalone build. It writes a bitstream and raw flash image without opening a hardware target. For a clean project use create.tcl in a new folder containing rtl, sim and constraints.
