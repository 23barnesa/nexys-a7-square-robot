# Motor Controller Interface Control Document

| Document item | Value |
| --- | --- |
| Document ID | ICD-001 |
| Revision | 1.2 |
| Interface | VHDL entity Top |
| Reference platform | Nexys A7-100T with L298N dual H-bridge |
| Intended reader | Designer connecting an upstream command source to the motor controller |

## 1. Integration overview

Instantiate **Top** as a black box. Your code writes two **parallel VHDL buses**, `SpeedIn` and `TurnIn`. Drive each word as a whole and keep the two words stable together for the time shown below. A serial link, if used, must assemble the two words before writing these ports.

## 2. Port definition

All command bits use active-high binary logic. Bus indices below are written most-significant bit first.

| Port | What your code provides |
| --- | --- |
| `mclk` | Input, 1 bit. Supply the board's 100 MHz clock (10 ns period). |
| `clr` | Input, 1 bit, active high. Tie to `'0'` for normal operation. This synchronously resets the divider, command registers, movement state and turn counter. |
| `SpeedIn(2 downto 0)` | Input, 3 bits. Speed and direction word. |
| `TurnIn(9 downto 0)` | Input, 10 bits. Turn direction and angle word. |

| `IN1`, `IN2` | Outputs, 1 bit each. Right motor direction inputs on the L298N. |
| `IN3`, `IN4` | Outputs, 1 bit each. Left motor direction inputs on the L298N. |
| `ENA`, `ENB` | Outputs, 1 bit each. Active-high PWM enables for the right and left motor. Low disables the corresponding bridge. |

The supplied XDC maps the motor outputs to JD1, JD2, JD3 (right) and JD7, JD8, JD9 (left), in direction, direction, enable order. These are 3.3 V logic signals. Use a common FPGA and driver ground. Motor power is supplied to the driver separately. If your design instantiates Top inside a different board top, apply the constraints to that board top's external port names.

## 3. Command word encoding

**SpeedIn:** Bit 2 sets straight direction (`0` forward, `1` reverse). Bits 1:0 select `00` stop, `01` slow, `10` medium, or `11` fast.

**TurnIn:** Bit 9 sets turn direction (`0` clockwise, `1` counterclockwise). Bits 8:0 carry the **unsigned angle in whole degrees**, from 0 to 360. The block rounds to the nearest 45 degrees. Use all zeros for straight drive. Values above 360 are outside the supported command range and the current implementation decodes them to zero turn steps. Straight speed is a duty command, with nominal values of 0%, 33%, 50%, and 100% respectively. Send the angle in degrees to Top, so 90 degrees goes in as binary 90.

| Command | SpeedIn | TurnIn |
| --- | --- | --- |
| Stop or idle | `000` | `0000000000` |
| Forward, medium | `010` | `0000000000` |
| Forward, fast | `011` | `0000000000` |
| Reverse, fast | `111` | `0000000000` |
| Turn clockwise 90 degrees | `011` | `0001011010` |
| Turn counterclockwise 90 degrees | `011` | `1001011010` |

## 4. Command timing and sequencing

The command buses are sampled on a common 100 MHz clock using an enable at roughly 190 Hz (one sample every 5.26 ms). Commands can take several samples to take effect. The timing below is the working demo sequence. The interface has no valid, ready, or done port. Change both command words together from the same command source and satisfy the receiving logic's timing. For an unrelated clock domain, provide a coherent bus transfer in the upstream integration.

- **Drive straight:** Keep the desired speed word and zero turn word on the inputs for as long as you want to drive. Set both words to zero to stop straight drive.
- **Switch from straight to a turn:** First set both inputs to zero. Allow several sample periods for the previous output to drop. MouseLogic also gates the outputs and clears the motor state between routes.
- **Request one turn:** Set a **nonzero speed selector** and the turn word together. Hold both for **150 ms**, then set both to zero. The speed selector allows the command to start. The block uses its fixed turn speed and finishes the turn after the request clears. A held nonzero turn request cannot repeat until a zero turn has been sampled.
- **Send the next command after the corner:** For a 90-degree command, the working demo waits **1.9 seconds from the start of the turn request** before sending the next straight command. This includes the 150 ms request, the rest of the 1.7 s corner window, and a 200 ms pause. Longer angles may need more time. The block exposes no ready or done signal.

## 5. Integration example

| Time from start | SpeedIn | TurnIn | Action |
| --- | --- | --- | --- |
| 0 to 750 ms | `011` | `0000000000` | Drive forward |
| 750 to 950 ms | `000` | `0000000000` | Stop before turning |
| 950 to 1100 ms | `011` | `0001011010` | Request one clockwise 90-degree turn |
| 1100 to 2850 ms | `000` | `0000000000` | Clear request and allow the turn to finish |
| At 2850 ms | `011` | `0000000000` | Start the next side |

## 6. Startup and stop behavior

Drive both command buses to zero at startup and between requests. Clearing both inputs during a turn lets that turn finish. The active MouseLogic wrapper gates both enables and asserts clr on an interrupted route. Its output pin order swaps IN3 and IN4 to compensate for the installed left motor wiring.
