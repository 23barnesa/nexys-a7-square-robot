
## Bluetooth telemetry (Pmod BLE on JC)
The robot streams its sensor readings, decisions and motor pins to a laptop over a pair of Pmod BLE (RN4871) modules. It only listens: nothing in the BLE path drives navigation or the motors.

Wiring: Pmod BLE in JC, both rows (JC2 module RXD, JC3 module TXD, JC8 RST_N, JC9 MODE). A second Pmod BLE on the laptop through a USB-UART adapter.

One-time module setup (115200 baud terminal, `$$$` then commands):
- Laptop module: `SS,C0`, `R,1`, then `$$$` and `D`. Copy the 12 hex digits after `BTA=`.
- FPGA module: `SS,C0`, `R,1`.
- Put the laptop module's address in the `BLE_MAC` generic of `MouseLogic` (and `BLE_ADDR_TYPE` = '1' if it uses a random address), then rebuild.

After power-up the FPGA connects by itself (`$$$`, `C,0,<MAC>`, `I`) and retries with a module reset if any step times out or the link drops. Pressing BTNC does not drop the link.

Each line (every 25 ms, 31 bytes) is `>TTTTNNNEEESSSWWWHFOYPRRRMXSAW` in hex: ms timestamp, N/E/S/W cm, has_reading, read_failed, open route, nearby, SpeedIn, TurnIn, IN1..IN4, permit/ENA/ENB/armed, escape phase, active route, wanted route. See rtl/ble_telemetry.vhd.

Laptop:
```
pip install pyserial matplotlib
python tools/mouse_telemetry.py ports
python tools/mouse_telemetry.py live -p COM8 -o run1.csv --plot run1.png
python tools/mouse_telemetry.py analyze run1.csv --plot run1.png
```
The report covers link loss, per-sensor health (spikes, missed echoes, stuck values), decision problems (driving forward into a close or blind front, turning toward a side that just read close, and what started each turn), and a commanded-versus-observed motion check that points at a reversed or swapped motor or sensor side.

Simulation: `tb_ble_link` (VHDL 2008) checks the connect sequence, the line format and reconnect after a disconnect against a model of the module.
