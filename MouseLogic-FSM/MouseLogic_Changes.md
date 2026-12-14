# MouseLogic-FSM: Changes, Forward-Drive Fix, and New Additions

Target: Nexys A7-100T, Vivado 2024.2. Synthesis top: `MouseLogic`.

This summarizes what changed between the older snapshot (`MouseLogic-FSM.zip` on the `mouse_logic_v1` branch, Dec 12) and the current working version (Dec 13). The current version is the one the last bitstream was built from.

---

## 1. The fix that made forward driving work

**File:** `rtl/escape_control.vhd`, line 117

```vhdl
-- before
port map(command_valid=>valid,heading=>heading,speed_select=>"10", ...
-- after
port map(command_valid=>valid,heading=>heading,speed_select=>"11", ...
```

**What it does:** `escape_control` hands every route it picks to `sensor_command_encoder` with a hard-coded speed. `"10"` is the medium speed, which `PWMFlicker` turns into a **50% duty** enable (`x"7F"`). `"11"` is the fast speed, which gives **100% duty** (`x"FF"`).

**Why it mattered:** at 50% duty the motors didn't drive forward reliably. Turns still worked, because `MoveCmd` drives timed turns (S7/S8) at full duty on its own. That's why forward and turning looked like they couldn't both work at once. With 100% duty, straight driving gets the same full enable that the turns already had.

`PWMFlicker.vhd` itself is **unchanged**. The duty table (`x"55"` → 1/3, `x"7F"` → 1/2, `x"FF"` → full, 5000-tick period) is the same. Only the speed that `escape_control` asks for changed.

**Not present:** `MouseLogic.vhd` passes IN1–IN4 straight through. There is **no left-motor inversion** in this version.

---

## 2. Earlier fixes already in this version (from `CHANGES.md`)

These were in place before tonight and are still there.

### Movement state machine (`MoveCmd.vhd`, `SpeedDecode.vhd`)
- States S4 and S5 accept a turn request even when the speed hasn't changed. `NextState` is combinational.
- S6 captures the turn direction and count on entry. S7 and S8 run for **73 ticks per 45°**. The turn count must return to zero before another turn request.
- `SpeedDecode` reads the current input directly.
- LED14 lights when the enabled motors are commanded in opposite directions (a pivot).

### Sensor timeout handling
- `distance_unit.vhd` reports a deadline reached during the echo wait or measurement **separately** from invalid pulses and pre-trigger faults.
- `sensor_system_datapath.vhd` stores that timeout bit per direction, and `sensor_system.vhd` passes it through. The `raw distance`, `has_reading` and `read_failed` outputs keep their original meaning.
- `SensorEscape100T.vhd` only counts a timeout once ECHO is low. Failed readings no longer show a stale closest distance. LED8–LED11 still show failed attempts, including open-space timeouts.
- `escape_control.vhd` lets a timed-out front or side count as an open route even with no prior valid reading. A timeout alone can't start movement.
- Reverse still requires at least 50 cm measured at the rear. It ends at 40 cm or after 400 ms.
- A timed turn can finish if the obstacle disappears.

> ⚠ A disconnected or stuck-low echo line looks like open space. Test with the wheels lifted first, and check each sensor against a nearby target before driving.

---

## 3. New: Bluetooth telemetry (Pmod BLE)

The car now streams its sensor readings, decisions and motor pins to a laptop over a pair of Pmod BLE (RN4871) modules. **It only listens.** Nothing in the BLE path drives navigation or the motors, and pressing BTNC doesn't drop the link.

### New files

| File | Purpose |
|---|---|
| `rtl/ble_uart.vhd` | UART transmitter and receiver for the module (115200 baud) |
| `rtl/ble_link.vhd` | Connection manager. Enters command mode (`$$$`), connects (`C,0,<MAC>`), starts the data stream (`I`), and resets and retries the module if a step times out or the link drops. |
| `rtl/ble_telemetry.vhd` | Packs a snapshot into one text line every `SAMPLE_MS` |
| `rtl/ble_debug_link.vhd` | Wrapper that ties the three above together, with power-on delay |
| `sim/tb_ble_link.vhd` | Testbench (VHDL 2008). Checks the connect sequence, line format, and reconnect after a drop against a model of the module. |
| `tools/mouse_telemetry.py` | Laptop script that logs and analyzes a run |

### Changed files (debug outputs only, behavior unchanged)
- `MouseLogic.vhd`: new BLE ports and generics. Motor pins now go through internal signals (`in1_i` … `enb_i`) so they can also be sent as telemetry.
- `SensorEscape100T.vhd`: new debug outputs `open_route_o`, `dbg_phase`, `dbg_active`, `dbg_wanted`, `dbg_nearby`.
- `escape_control.vhd`: drives those debug signals (phase: settle/choose/drive/request_turn/finish_turn = 0–4; route: stop/forward/right/reverse/left = 0–4).
- `constraints/MouseLogic.xdc`: BLE pins added.

### Wiring (JC header)

| Signal | Pin | Direction |
|---|---|---|
| `ble_txd` | JC2 (F6) | FPGA → module RXD |
| `ble_rxd` | JC3 (J2) | module TXD → FPGA |
| `ble_rst_n` | JC8 (J3) | FPGA → RST_N |
| `ble_mode` | JC9 (J4) | FPGA → MODE |

A second Pmod BLE connects to the laptop through a USB-UART adapter.

### One-time module setup
Use a 115200 baud terminal. Type `$$$`, then the commands below.
- **Laptop module:** `SS,C0`, `R,1`. Then `$$$` again and `D`. Copy the 12 hex digits after `BTA=`.
- **FPGA module:** `SS,C0`, `R,1`.
- Put the laptop module's address in the `BLE_MAC` generic of `MouseLogic` (currently `"74D5C65CE29A"`). If the laptop module uses a random address, set `BLE_ADDR_TYPE => '1'`. Then rebuild.

### Generics on `MouseLogic`

| Generic | Current value | Meaning |
|---|---|---|
| `BLE_MAC` | `"74D5C65CE29A"` | Laptop module address |
| `BLE_ADDR_TYPE` | `'0'` | `'0'` public, `'1'` random |
| `BLE_SAMPLE_MS` | `50` | Milliseconds between telemetry lines |

> The README says one line every 25 ms. That's the default inside `ble_debug_link`, but `MouseLogic` overrides it to **50 ms**.

### Line format
Each line is 31 bytes, in hex:

```
>TTTTNNNEEESSSWWWHFOYPRRRMXSAW
```

| Field | Content |
|---|---|
| `TTTT` | Timestamp (ms) |
| `NNN` `EEE` `SSS` `WWW` | North, east, south and west distance (cm) |
| `H` | `has_reading` (4 bits) |
| `F` | `read_failed` (4 bits) |
| `O` | Open route |
| `Y` | Nearby |
| `P` | `SpeedIn` |
| `RRR` | `TurnIn` |
| `M` | IN1–IN4 |
| `X` | permit / ENA / ENB / armed |
| `S` `A` `W` | Escape phase, active route, wanted route |

See `rtl/ble_telemetry.vhd` for the exact bit packing.

### Laptop tool
```
pip install pyserial matplotlib
python tools/mouse_telemetry.py ports
python tools/mouse_telemetry.py live -p COM8 -o run1.csv --plot run1.png
python tools/mouse_telemetry.py analyze run1.csv --plot run1.png
```
The report covers:
- **Link:** any dropouts.
- **Sensor health, per side:** brief false close readings, missed echoes, and stuck values.
- **Decisions:** driving forward into a close or blind front, turning toward a side that just read close, and which reading started each turn.
- **Commanded vs. observed motion:** points at a reversed or swapped motor, or a swapped sensor side.

---

## 4. Testing

| Testbench | Covers |
|---|---|
| `sim/tb_escape.vhd` | Route decisions (simulation top) |
| `tests/tb_priority.vhd` | Six direct movement tests (VHDL 2008) |
| `sim/tb_ble_link.vhd` | BLE connect, line format, reconnect |
| `sim/tb_distance_unit.vhd`, `tb_sensor_system.vhd`, `tb_sensor_board_top.vhd`, `tb_class_components.vhd` | Sensor subsystem |

---

## 5. Note on recovering these files

These files were never committed. On Dec 14, switching branches in GitHub Desktop moved them into an automatic stash (`stash@{0}`, "On mouse_logic_v1"). They were restored with:

```
git checkout stash@{0} -- MouseLogic-FSM
```

**Commit and push `MouseLogic-FSM/` so this can't happen again.**
