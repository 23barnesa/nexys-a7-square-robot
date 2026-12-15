# Cat_logic: CAT (chaser) car link, odometry, and display

ECE5710 final project. Vivado project: `cat_logic/cat_logic.xpr` (Nexys A7-100T).

This project builds **two bitstreams** from one source tree. Pick the top in Vivado (Sources → right-click → *Set as Top*):

| Top | Board | Job |
|---|---|---|
| `CAT_SENDER` | Central board (keyboard + VGA) | Connects to the car over BLE, sends keyboard drive commands, receives the car's pose, draws it on VGA |
| `cat_receiver` | Car board | Drives the motors from received commands, reads two AS5600 wheel encoders, computes the pose (odometry), streams it back |

---

## System overview

```
 CENTRAL BOARD (CAT_SENDER)                                   CAR BOARD (cat_receiver)
 PS/2 keyboard -> keyboard_ctrl -> motor_ctrl -> bt_packet ─┐
                                                            v
                    BLE_CONNECT (RN4871 central: connect FSM + TX mux)  ==BLE==>  uart_rx -> command decode -> motors (JA)
                            │ rx_data / rx_done / streaming                         
                            v                                                       AS5600 L ─┐ encoder_read (I2C + wheel_counter)
                    streaming_receive_FSM -> packet (x, y, heading)                 AS5600 R ─┘        │ deltaL / deltaR
                            │                                                                           v
                            v                                                                     State_update (odometry)
                    car_display -> VGA                                                                  │ x_pix, y_pix, heading
                                                                    <==BLE==  uart_tx <- streaming_transmit_fsm <- send_per (25 Hz tick)
```

All UART / BLE / odometry logic on both boards runs on **clk25** (100 MHz / 4 from `clkdiv`). `car_display` makes its own 25 MHz pixel clock from `mclk` and synchronizes its inputs.

---

## Link protocol

**UART:** 115200 baud, 8N1 (`bit_time = 0xD7` at 25 MHz). The comment in `uart_tx.vhd` says 9600, which is wrong.

**Commands (central → car), 1 byte every 10 ms** (`bt_packet`):

```
1 0 1 K F R L T     K = kill, F = forward, R = reverse, L = turn left, T = turn right
```
The car accepts a byte only if it starts with `101`, and stops the motors if no command arrives for 200 ms.

**Pose packet (car → central), 5 bytes at 25 packets/s:**

30-bit word = `"000" & x(10 bits) & y(9 bits) & heading(8 bits)`, split into 6-bit chunks:

| Byte | Header | Payload |
|---|---|---|
| 0 | `11` | word(29..24) |
| 1 | `10` | word(23..18) |
| 2 | `10` | word(17..12) |
| 3 | `10` | word(11..6) |
| 4 | `10` | word(5..0) |

- `11` marks a start byte, so the receiver resyncs on any start byte.
- ASCII status text from the RN4871 has a top bit of 0, so the receiver ignores it.
- x is 0–639 and y is 0–319 (screen pixels, clamped on the car). Heading is 0–255 for one full turn, 0 = +x.
- Example: start pose x = 320, y = 160, heading = 0 → `C2 A0 8A 80 80`.

---

## BLE connection (central side, `top_fsm` inside `BLE_CONNECT`)

The command strings live in `string_sender` (`SCRIPT`), separated by `|`:

| State | Sends | Waits for | Timeout |
|---|---|---|---|
| C1/A1 | `$$$` | `CMD>` | 1 s |
| C2/A2 | `C,0,<MAC>\r` | `%CONNECT` | 5 s |
| W2 | — | 300 ms settle | — |
| C3/A3 | `I\r` | `%STREAM_OPEN` | 1 s |
| C4/W4 | `---\r` | 100 ms | — |
| STREAMING | the TX mux switches to `bt_packet` | `%DISCONNECT` → BACKOFF | — |

On a timeout or disconnect it goes to BACKOFF, pulses the module reset (`jc8`) and starts over.
The peer MAC is the `MAC` constant in `string_sender.vhd`.

`streaming_out` from BLE_CONNECT gates `rx_done` into `streaming_receive_FSM`, so the receiver only listens once connected.

---

## Odometry (car, `State_update`)

The model follows the Olson differential-drive primer:

```
dL = K·ΔL      dR = K·ΔR                (mm, from encoder counts)
d  = (dL + dR)/2
φ  = (dR − dL)/L                        (heading change)
x += d·cos θ    y += d·sin θ            (world y up; flipped at screen output)
```

- `encoder_read` = Larson `i2c_master` + `i2c_stateMachine` (reads AS5600 RAW ANGLE `0x0C/0x0D`, address `0x36`) + `wheel_counter`. `wheel_counter` handles 4096-count wraparound and gives a signed delta per read.
- `State_update_FSM` waits for **both** wheels' `delta_valid`, then does CALC → MOVE (x, y) → TURN (heading). If one encoder stops answering, the pose freezes.
- `sin`/`cos` come from a 256-entry Q2.14 LUT in `trig_pkg`. The heading is 16-bit binary angle, and its top 8 bits are sent.

**Constants** (`State_update_datapath.vhd`):

| Constant | Value | Formula | Measured |
|---|---|---|---|
| `K` (Q0.16, mm/count) | 3217 | π·D / 4096 · 2¹⁶ | wheel D = 64 mm |
| `PHI` (Q7.8, heading units per mm of dR−dL) | 10114 | 65536 / (2π·L) · 2⁸ | track L = 264 mm |
| `S` (Q0.16, px/mm) | 20972 | 640 / W · 2¹⁶ | 640 px = 2000 mm |

Limits: K and S must be < 65536, and PHI ≤ 32767 (L ≥ 82 mm).
To calibrate, push the car exactly 1 m and scale K by the expected/actual pixel distance. Then spin it 4 full turns and scale PHI by expected/actual heading.

Wheel direction is set by the `REVERSE` generic on each `encoder_read` (currently L = `true`, R = `false`). Pushing the car forward should increase x.

---

## Pinout

**Car (`cat_receiver`)**

| Pins | Use |
|---|---|
| JA1, JA2, JA7, JA8 | Motor driver direction (IN1–IN4) |
| JA3, JA9 | Motor enables (`not kill`) |
| JB3 / JB4 | Left AS5600 SDA / SCL |
| JB1 / JB2 | Right AS5600 SDA / SCL |
| JB5 / JB6 | GND / 3.3 V for both encoders |
| JC2 / JC3 | BLE TX / RX |
| JC8 / JC9 | BLE RST_N (held high) / MODE |
| btn(3) | Reset |

AS5600 boards: SDA/SCL already have 10k pull-ups on the board. Leave OUT/GPO unconnected, and use I²C only.
The pin comments in `cat_receiver.vhd` (JB1 = "scl R" etc.) are wrong. The port map is what was verified on hardware.

**Central (`CAT_SENDER`)**

| Pins | Use |
|---|---|
| PS2C / PS2D | USB keyboard (W/A/S/D, kill key) |
| JC2 / JC3 | BLE TX / RX |
| JC8 / JC9 | BLE reset / mode |
| VGA | Car display |
| TxD (D4) | Copy of BLE TX to the PC's USB-UART, for debugging |
| btn(3) | Reset |

---

## Debug features

**Central board LEDs / switches:**

| | Meaning |
|---|---|
| ld0 | BLE connected and streaming |
| ld1 | Toggles on every received pose packet (flickers at 25 Hz) |
| ld7–2 | heading(7..2) of the last packet |
| ld15–8 | x(9..2) of the last packet (`01010000` = 320) |
| sw0 up | Test mode: switches drive the display instead of packets (sw15–8 = x/4, sw7–1 = heading/2) |

**Car board LEDs:**

| | Meaning |
|---|---|
| ld0 / ld1 | Toggle on left / right encoder `delta_valid` (they look half-bright when both encoders read) |
| ld2 | Left wheel is turning |
| ld3 | heading ≥ 128 (changes when the car is spun) |

**Encoder check on its own:** set `i2c_top` as top. Wire SDA → JB3 and SCL → JB4. ld0 is `ack_error` (on = chip not answering). With sw1 and sw0 up, ld15–1 show the raw angle.

---

## Building and flashing

1. Set the top (`CAT_SENDER` or `cat_receiver`) and generate the bitstream.
2. Make the flash image in the Tcl Console. Use forward slashes, and change the name for the other top:
   ```tcl
   write_cfgmem -format mcs -size 16 -interface SPIx4 -force -loadbit {up 0x0 C:/Users/anixh/Desktop/ECE5710/Final_Project/Cat_logic/cat_logic/cat_logic.runs/impl_1/cat_receiver.bit} -file C:/Users/anixh/Desktop/ECE5710/Final_Project/Cat_logic/cat_receiver.mcs
   ```
   Check that the `.bit` date in the printed table is from the build you just ran.
3. Hardware Manager: right-click `xc7a100t_0` → *Add Configuration Memory Device* → `s25fl128sxxxxxx0-spi-x1_x2_x4` → program with the `.mcs` + `.prm`.
4. Set JP1 to **QSPI**, then press **PROG** or power-cycle. While flash programming is finishing, the design isn't running yet; it starts after PROG or a power cycle.

Gotchas that cost time:
- **Stale flash.** A board running from battery boots whatever is in flash, not your last JTAG download. Regenerate the `.mcs` after every rebuild.
- **VHDL-93 port maps.** Vivado's default is VHDL-93, which doesn't allow function calls (e.g. `resize(...)`) in a port map. Assign the value to a signal first.

---

## Files

| File | Role |
|---|---|
| `new/CAT_SENDER.vhd` | Central top |
| `new/cat_receiver.vhd` | Car top |
| `new/BLE_CONNECT.vhd` | RN4871 connect FSM wrapper, UARTs, string matchers, TX mux, `streaming_out` |
| `new/streaming_receive_FSM.vhd` | 5-byte packet receiver (WAITSTART / COLLECT) |
| `new/streaming_transmit_fsm.vhd` | 5-byte packet sender (IDLE / LOAD / START_BYTE / WAIT_HI / WAIT_LO) |
| `new/send_per.vhd` | Periodic send tick (`PERIOD` clocks) |
| `imports/sources_1/new/top_fsm.vhd` | BLE connection state machine |
| `imports/sources_1/new/string_sender.vhd`, `str_match.vhd` | Command script sender / response matcher |
| `imports/sources_1/new/encoder_read.vhd` | One wheel: I²C master + AS5600 read FSM + wheel_counter |
| `imports/sources_1/new/i2c_stateMachine.vhd` | AS5600 register read sequence |
| `imports/sources_1/new/wheel_counter.vhd` | Angle → signed delta with wraparound |
| `imports/sources_1/new/i2c_top.vhd` | Standalone encoder test top |
| `imports/sources_1/imports/Downloads/i2c_master.vhd` | Larson I²C master (Digi-Key, v2.2) |
| `imports/sources_1/imports/Example 25/*` | Class UART rx/tx, clkdiv |
| `imports/new/State_update*.vhd`, `state_update_FSM.vhd`, `N_reg*.vhd` | Odometry datapath + control |
| `imports/new/trig_pkg.vhd` | Sine LUT (Q2.14) |
| `imports/new/car_display.vhd`, `vga_640X480.vhd` | Rotated-rectangle car display, class VGA controller |
| `imports/rtl/*` | Keyboard, motor control, command packet (Owen) |
| `constrs_1/imports/new/const.xdc` | Pin constraints for both tops |

---

## AI usage

Written with Claude (Anthropic) assistance:
- `car_display.vhd`: generated (declared in the file header)
- `trig_pkg.vhd`: LUT values generated
- `streaming_transmit_fsm.vhd`: written by Claude in the class FSM style
- Other modules (BLE_CONNECT, top_fsm, receiver FSM, State_update, wheel_counter, i2c_stateMachine) were written by the team. Claude was used for explanation, review and debugging.
