library ieee;
use ieee.std_logic_1164.all;

-- Nexys A7-100T board top. Both subsystems receive the same 100 MHz clock.
entity MouseLogic is
    generic (
        NEAR_CM  : positive := 25;
        CLEAR_CM : positive := 40;
        -- Pmod BLE telemetry. BLE_MAC is the LAPTOP module's address
        -- ("D" command on that module, BTA= line, 12 hex digits, no colons).
        BLE_MAC       : string    := "74D5C65CE29A";
        BLE_ADDR_TYPE : character := '0';      -- '0' public, '1' random
        BLE_SAMPLE_MS : positive  := 50        -- one telemetry line every 50 ms
    );
    port (
        mclk, btnc, armed : in std_logic;
        jb1_trig, jb3_trig, jb7_trig, jb9_trig : out std_logic;
        jb2_echo, jb4_echo, jb8_echo, jb10_echo : in std_logic;
        a_to_g : out std_logic_vector(6 downto 0);
        an     : out std_logic_vector(7 downto 0);
        dp     : out std_logic;
        ld     : out std_logic_vector(15 downto 0);
        IN1, IN2, IN3, IN4, ENA, ENB : out std_logic;
        -- Pmod BLE on JC: JC2 module RXD, JC3 module TXD, JC8 RST_N, JC9 MODE
        ble_txd, ble_rst_n, ble_mode : out std_logic;
        ble_rxd : in std_logic
    );
end entity MouseLogic;

architecture Structural of MouseLogic is
    signal sensor_leds : std_logic_vector(15 downto 0);
    signal speed_cmd : std_logic_vector(2 downto 0);
    signal turn_cmd  : std_logic_vector(9 downto 0);
    signal permit, pwm_a, pwm_b : std_logic;
    signal in1_i, in2_i, in3_i, in4_i, ena_i, enb_i : std_logic;

    -- telemetry taps
    signal n_cm, e_cm, s_cm, w_cm : std_logic_vector(8 downto 0);
    signal has_rd, rd_fail, open_rt, near : std_logic_vector(3 downto 0);
    signal phase, act, want : std_logic_vector(2 downto 0);
    signal motor_pins : std_logic_vector(3 downto 0);
begin
    U_Sensors : entity work.SensorEscape100T
        generic map (NEAR_CM => NEAR_CM, CLEAR_CM => CLEAR_CM)
        port map (
            mclk => mclk, btnc => btnc, armed => armed,
            jb1_trig => jb1_trig, jb2_echo  => jb2_echo,
            jb3_trig => jb3_trig, jb4_echo  => jb4_echo,
            jb7_trig => jb7_trig, jb8_echo  => jb8_echo,
            jb9_trig => jb9_trig, jb10_echo => jb10_echo,
            a_to_g => a_to_g, an => an, dp => dp, ld => sensor_leds,
            north_cm => n_cm, east_cm => e_cm, south_cm => s_cm, west_cm => w_cm,
            has_reading => has_rd, read_failed => rd_fail,
            SpeedIn => speed_cmd, TurnIn => turn_cmd, permit => permit,
            open_route_o => open_rt,
            dbg_phase => phase, dbg_active => act, dbg_wanted => want,
            dbg_nearby => near
        );

    -- clr resets only the clock divider. Keep it running so an interrupted
    -- turn can finish internally while the sensor block holds permit low.
    U_Motors : entity work.Top
        port map (
            mclk => mclk, clr => '0',
            SpeedIn => speed_cmd, TurnIn => turn_cmd,
            IN1 => in1_i, IN2 => in2_i, IN3 => in3_i, IN4 => in4_i,
            ENA => pwm_a, ENB => pwm_b
        );

    -- Only s7 and s8 drive opposite directions at full duty.
    ld(13 downto 0) <= sensor_leds(13 downto 0);
    ld(14) <= (in1_i xor in3_i) and pwm_a and pwm_b and permit;
    ld(15) <= sensor_leds(15);

    ena_i <= pwm_a and permit;
    enb_i <= pwm_b and permit;

    motor_pins <= in1_i & in2_i & in3_i & in4_i;
    IN1 <= in1_i; IN2 <= in2_i; IN3 <= in3_i; IN4 <= in4_i;
    ENA <= ena_i; ENB <= enb_i;

    -- Bluetooth telemetry (listen-only: nothing here drives navigation or motors)
    U_BLE : entity work.ble_debug_link
        generic map (MAC => BLE_MAC, ADDR_TYPE => BLE_ADDR_TYPE,
                     SAMPLE_MS => BLE_SAMPLE_MS)
        port map (
            mclk => mclk, ble_rxd => ble_rxd, ble_txd => ble_txd,
            ble_rst_n => ble_rst_n, ble_mode => ble_mode,
            streaming => open, stage => open,
            north_cm => n_cm, east_cm => e_cm, south_cm => s_cm, west_cm => w_cm,
            has_reading => has_rd, read_failed => rd_fail,
            open_route => open_rt, nearby => near,
            speed_cmd => speed_cmd, turn_cmd => turn_cmd,
            motor_in => motor_pins,
            permit => permit, ena => ena_i, enb => enb_i, armed => armed,
            phase => phase, active => act, wanted => want
        );
end architecture Structural;
