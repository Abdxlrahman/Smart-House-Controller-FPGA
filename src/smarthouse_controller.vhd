-- ============================================================
-- SmartHouse Controller - single file
-- Order: ROM -> Output Unit -> Control Unit -> Top (Structural)
-- ============================================================

-- ------------------------------------------------------------
-- 1. Waveform ROM
-- ------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity SmartHouse_Waveform_ROM is
    port (
        page        : in  integer range 0 to 1;
        address     : in  integer range 0 to 31;
        duty_cycle  : out unsigned(9 downto 0)
    );
end SmartHouse_Waveform_ROM;

architecture Behavioral of SmartHouse_Waveform_ROM is
    type rom_type is array (0 to 31) of unsigned(9 downto 0);
    type rom_matrix_type is array (0 to 1) of rom_type;

    constant WAVEFORM_ROM : rom_matrix_type := (
        0 => (
            to_unsigned(0, 10), to_unsigned(2, 10),
            to_unsigned(5, 10), to_unsigned(9, 10),
            to_unsigned(15, 10), to_unsigned(23, 10),
            to_unsigned(34, 10), to_unsigned(47, 10),
            to_unsigned(64, 10), to_unsigned(85, 10),
            to_unsigned(110, 10), to_unsigned(139, 10),
            to_unsigned(174, 10), to_unsigned(215, 10),
            to_unsigned(262, 10), to_unsigned(316, 10),
            to_unsigned(377, 10), to_unsigned(446, 10),
            to_unsigned(523, 10), to_unsigned(608, 10),
            to_unsigned(703, 10), to_unsigned(807, 10),
            to_unsigned(921, 10), to_unsigned(1023, 10),
            to_unsigned(921, 10), to_unsigned(807, 10),
            to_unsigned(703, 10), to_unsigned(608, 10),
            to_unsigned(523, 10), to_unsigned(446, 10),
            to_unsigned(377, 10), to_unsigned(316, 10)
        ),
        1 => (
            to_unsigned(0, 10), to_unsigned(33, 10),
            to_unsigned(66, 10), to_unsigned(99, 10),
            to_unsigned(132, 10), to_unsigned(165, 10),
            to_unsigned(198, 10), to_unsigned(231, 10),
            to_unsigned(264, 10), to_unsigned(297, 10),
            to_unsigned(330, 10), to_unsigned(363, 10),
            to_unsigned(396, 10), to_unsigned(429, 10),
            to_unsigned(462, 10), to_unsigned(495, 10),
            to_unsigned(528, 10), to_unsigned(561, 10),
            to_unsigned(594, 10), to_unsigned(627, 10),
            to_unsigned(660, 10), to_unsigned(693, 10),
            to_unsigned(726, 10), to_unsigned(759, 10),
            to_unsigned(792, 10), to_unsigned(825, 10),
            to_unsigned(858, 10), to_unsigned(891, 10),
            to_unsigned(924, 10), to_unsigned(957, 10),
            to_unsigned(990, 10), to_unsigned(1023, 10)
        )
    );
begin
    duty_cycle <= WAVEFORM_ROM(page)(address);
end Behavioral;

-- ------------------------------------------------------------
-- 2. Output Unit
-- ------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity SmartHouse_Output_Unit is
    port (
        btn             : in  STD_LOGIC_VECTOR(3 downto 1);
        btn0            : in  STD_LOGIC;
        state_in        : in  STD_LOGIC_VECTOR(1 downto 0);
        led_pattern     : in  STD_LOGIC_VECTOR(3 downto 0);
        direction       : in  STD_LOGIC;
        alert_flash     : in  STD_LOGIC;
        emergency_flash : in  STD_LOGIC;
        pwm_count       : in  unsigned(9 downto 0);
        duty_cycle      : in  unsigned(9 downto 0);
        emergency       : in  STD_LOGIC;
        led             : out STD_LOGIC_VECTOR(3 downto 0);
        rgb_r           : out STD_LOGIC;
        rgb_g           : out STD_LOGIC;
        rgb_b           : out STD_LOGIC
    );
end SmartHouse_Output_Unit;

architecture Behavioral of SmartHouse_Output_Unit is
begin
    process(btn, btn0, state_in, led_pattern, direction, alert_flash,
            emergency_flash, pwm_count, duty_cycle, emergency)
        variable led_temp   : STD_LOGIC_VECTOR(3 downto 0);
        variable red_temp   : STD_LOGIC;
        variable green_temp : STD_LOGIC;
        variable blue_temp  : STD_LOGIC;
    begin
        led_temp := led_pattern;
        red_temp := '0';
        green_temp := '0';
        blue_temp := '0';

        case state_in is
            when "00" =>                         -- HVAC: green PWM
                if pwm_count < to_unsigned(51, 10) then
                    green_temp := '1';
                end if;

            when "01" =>                         -- Scanner: direction colours
                if direction = '0' then
                    blue_temp := '1';
                else
                    red_temp := '1';
                    green_temp := '1';
                end if;

            when "10" =>                         -- Welcome: ROM red PWM
                led_temp := "1111";
                if pwm_count < duty_cycle then
                    red_temp := '1';
                end if;

            when others =>                       -- Alert: opposite-phase flash
                if alert_flash = '1' then
                    led_temp := "1111";
                    red_temp := '0';
                else
                    led_temp := "0000";
                    red_temp := '1';
                end if;
        end case;

        if state_in = "00" or state_in = "01" then
            if btn(1) = '1' then led_temp(1) := '1'; end if;
            if btn(2) = '1' then led_temp(2) := '1'; end if;
            if btn(3) = '1' then led_temp(3) := '1'; end if;
        end if;

        if emergency = '1' then
            led_temp := "0000";
            red_temp := emergency_flash;
            green_temp := '0';
            blue_temp := '0';
        end if;

        if btn0 = '1' then
            led_temp := "0000";
            red_temp := '0';
            green_temp := '0';
            blue_temp := '0';
        end if;

        led <= led_temp;
        rgb_r <= red_temp;
        rgb_g <= green_temp;
        rgb_b <= blue_temp;
    end process;
end Behavioral;

-- ------------------------------------------------------------
-- 3. Control Unit
-- ------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity SmartHouse_Control_Unit is
    generic (
        CLK_DIV_NORMAL     : integer := 62500000;
        CLK_DIV_HIGH       : integer := 15625000;
        CLK_DIV_ALERT      : integer := 31250000;
        CLK_DIV_ROM_NORMAL : integer := 5000000;
        CLK_DIV_ROM_HIGH   : integer := 1250000
    );
    port (
        clk             : in  STD_LOGIC;
        btn0            : in  STD_LOGIC;
        btn             : in  STD_LOGIC_VECTOR(3 downto 1);
        sw              : in  STD_LOGIC_VECTOR(3 downto 0);
        duty_cycle      : in  unsigned(9 downto 0);
        led_pattern_out : out STD_LOGIC_VECTOR(3 downto 0);
        direction_out   : out STD_LOGIC;
        state_out       : out STD_LOGIC_VECTOR(1 downto 0);
        alert_flash_out : out STD_LOGIC;
        emergency_flash_out : out STD_LOGIC;
        pwm_count_out   : out unsigned(9 downto 0);
        emergency_out   : out STD_LOGIC;
        rom_address_out : out integer range 0 to 31;
        rom_page_out    : out integer range 0 to 1
    );
end SmartHouse_Control_Unit;

architecture Behavioral of SmartHouse_Control_Unit is

    -- FSM States (Lab 3)
    type state_type is (
        MODE_HVAC,
        MODE_SCANNER,
        MODE_WELCOME,
        MODE_ALERT
    );

    signal current_state, next_state : state_type
        := MODE_HVAC;

    -- LED sequencing (Lab 2)
    signal led_pattern : STD_LOGIC_VECTOR(3 downto 0)
        := "0001";

    -- '0': Moving towards bit 3
    -- '1': Moving towards bit 0
    signal direction : STD_LOGIC := '0';

    -- Clock dividers
    signal clk_div : integer range 0 to CLK_DIV_NORMAL
        := 0;

    signal speed_limit : integer range 1 to CLK_DIV_NORMAL;

    -- Alert mode timing
    signal alert_div : integer range 0 to CLK_DIV_ALERT
        := 0;

    signal alert_flash : STD_LOGIC := '0';

    -- Emergency timing
    signal emergency_div : integer range 0 to CLK_DIV_ALERT
        := 0;

    signal emergency_flash : STD_LOGIC := '1';

    -- PWM generator (Lab 4)
    signal pwm_count : unsigned(9 downto 0)
        := (others => '0');
    signal rom_address : integer range 0 to 31 := 0;
    signal rom_page : integer range 0 to 1 := 0;

    signal rom_div : integer range 0 to CLK_DIV_ROM_NORMAL
        := 0;

    signal rom_speed_limit : integer range 1 to CLK_DIV_ROM_NORMAL;

    -- Global safety interlock
    signal emergency : STD_LOGIC;

begin

    -- Speed selection
    speed_limit <= CLK_DIV_NORMAL when sw(2) = '0'
                   else CLK_DIV_HIGH;

    rom_speed_limit <= CLK_DIV_ROM_NORMAL
                       when sw(2) = '0'
                       else CLK_DIV_ROM_HIGH;

    -- ROM page selection
    rom_page <= 0 when sw(3) = '0' else 1;

    -- Emergency trigger: All three buttons
    emergency <= btn(1) and btn(2) and btn(3);

    -- Process 1: FSM Next State Logic
    process(sw)
    begin
        case sw(1 downto 0) is

            when "00" =>
                next_state <= MODE_HVAC;

            when "01" =>
                next_state <= MODE_SCANNER;

            when "10" =>
                next_state <= MODE_WELCOME;

            when others =>
                next_state <= MODE_ALERT;

        end case;
    end process;

    -- Process 2: FSM, Counters and Timing
    process(clk, btn0)
    begin

        -- Priority 1: Master Reset
        if btn0 = '1' then

            current_state <= MODE_HVAC;

            led_pattern <= "0001";
            direction <= '0';

            clk_div <= 0;

            alert_div <= 0;
            alert_flash <= '0';

            emergency_div <= 0;
            emergency_flash <= '1';

            rom_div <= 0;
            rom_address <= 0;

            pwm_count <= (others => '0');

        elsif rising_edge(clk) then

            -- Emergency Flash Counter
            -- Runs separately from normal operations
            if emergency = '1' then

                if emergency_div >= CLK_DIV_ALERT - 1 then
                    emergency_div <= 0;
                    emergency_flash <= not emergency_flash;
                else
                    emergency_div <= emergency_div + 1;
                end if;

            else

                emergency_div <= 0;
                emergency_flash <= '1';

            end if;

            -- Priority 2: Global Safety Interlock
            -- Freeze normal counters and FSM
            if emergency = '1' then

                null;

            -- Priority 3: Normal Operation
            else

                -- Free-running PWM counter
                pwm_count <= pwm_count + 1;

                -- Alert mode timing
                if current_state = MODE_ALERT then

                    if alert_div >= CLK_DIV_ALERT - 1 then
                        alert_div <= 0;
                        alert_flash <= not alert_flash;
                    else
                        alert_div <= alert_div + 1;
                    end if;

                else
                    alert_div <= 0;
                    alert_flash <= '0';
                end if;

                -- Update FSM State
                current_state <= next_state;

                -- Reset sequence when mode changes
                if current_state /= next_state then

                    clk_div <= 0;
                    rom_div <= 0;
                    rom_address <= 0;

                    led_pattern <= "0001";
                    direction <= '0';

                else

                    case current_state is

                        -- HVAC: Ring Counter
                        when MODE_HVAC =>

                            rom_div <= 0;
                            rom_address <= 0;

                            if clk_div >= speed_limit - 1 then

                                clk_div <= 0;

                                if led_pattern = "1000" then
                                    led_pattern <= "0001";
                                else
                                    led_pattern <=
                                        led_pattern(2 downto 0) & '0';
                                end if;

                            else
                                clk_div <= clk_div + 1;
                            end if;

                        -- Scanner: Ping-Pong Shift
                        when MODE_SCANNER =>

                            rom_div <= 0;
                            rom_address <= 0;

                            if clk_div >= speed_limit - 1 then

                                clk_div <= 0;

                                if direction = '0' then

                                    if led_pattern = "1000" then
                                        led_pattern <= "0100";
                                        direction <= '1';
                                    else
                                        led_pattern <=
                                            led_pattern(2 downto 0) & '0';
                                    end if;

                                else

                                    if led_pattern = "0001" then
                                        led_pattern <= "0010";
                                        direction <= '0';
                                    else
                                        led_pattern <=
                                            '0' & led_pattern(3 downto 1);
                                    end if;

                                end if;

                            else
                                clk_div <= clk_div + 1;
                            end if;

                        -- Welcome: ROM Animation
                        when MODE_WELCOME =>

                            led_pattern <= "1111";
                            clk_div <= 0;

                            if rom_div >= rom_speed_limit - 1 then

                                rom_div <= 0;

                                if rom_address = 31 then
                                    rom_address <= 0;
                                else
                                    rom_address <= rom_address + 1;
                                end if;

                            else
                                rom_div <= rom_div + 1;
                            end if;

                        -- Alert: Anti-phase Flash
                        when MODE_ALERT =>

                            clk_div <= 0;
                            rom_div <= 0;
                            rom_address <= 0;

                            if alert_flash = '1' then
                                led_pattern <= "1111";
                            else
                                led_pattern <= "0000";
                            end if;

                    end case;

                end if;

            end if;

        end if;
    end process;

    led_pattern_out <= led_pattern;
    direction_out <= direction;
    alert_flash_out <= alert_flash;
    emergency_flash_out <= emergency_flash;
    pwm_count_out <= pwm_count;
    emergency_out <= emergency;
    rom_address_out <= rom_address;
    rom_page_out <= rom_page;

    with current_state select
        state_out <= "00" when MODE_HVAC,
                     "01" when MODE_SCANNER,
                     "10" when MODE_WELCOME,
                     "11" when MODE_ALERT;
end Behavioral;

-- ------------------------------------------------------------
-- 4. Top level (Structural) - must stay LAST in the file
-- ------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity SmartHouse_Controller is
    generic (
        CLK_DIV_NORMAL     : integer := 62500000;
        CLK_DIV_HIGH       : integer := 15625000;
        CLK_DIV_ALERT      : integer := 31250000;
        CLK_DIV_ROM_NORMAL : integer := 5000000;
        CLK_DIV_ROM_HIGH   : integer := 1250000
    );
    Port (
        clk   : in STD_LOGIC;
        btn0  : in STD_LOGIC;
        btn   : in STD_LOGIC_VECTOR(3 downto 1);
        sw    : in STD_LOGIC_VECTOR(3 downto 0);
        led   : out STD_LOGIC_VECTOR(3 downto 0);
        rgb_r : out STD_LOGIC;
        rgb_g : out STD_LOGIC;
        rgb_b : out STD_LOGIC
    );
end SmartHouse_Controller;

architecture Structural of SmartHouse_Controller is
    signal s_led_pattern     : STD_LOGIC_VECTOR(3 downto 0);
    signal s_direction       : STD_LOGIC;
    signal s_state           : STD_LOGIC_VECTOR(1 downto 0);
    signal s_alert_flash     : STD_LOGIC;
    signal s_emergency_flash : STD_LOGIC;
    signal s_pwm_count       : unsigned(9 downto 0);
    signal s_emergency       : STD_LOGIC;
    signal s_rom_address     : integer range 0 to 31;
    signal s_rom_page        : integer range 0 to 1;
    signal s_duty_cycle      : unsigned(9 downto 0);
begin
    Control_Unit : entity work.SmartHouse_Control_Unit
        generic map (
            CLK_DIV_NORMAL     => CLK_DIV_NORMAL,
            CLK_DIV_HIGH       => CLK_DIV_HIGH,
            CLK_DIV_ALERT      => CLK_DIV_ALERT,
            CLK_DIV_ROM_NORMAL => CLK_DIV_ROM_NORMAL,
            CLK_DIV_ROM_HIGH   => CLK_DIV_ROM_HIGH
        )
        port map (
            clk => clk, btn0 => btn0, btn => btn, sw => sw,
            duty_cycle => s_duty_cycle,
            led_pattern_out => s_led_pattern,
            direction_out => s_direction,
            state_out => s_state,
            alert_flash_out => s_alert_flash,
            emergency_flash_out => s_emergency_flash,
            pwm_count_out => s_pwm_count,
            emergency_out => s_emergency,
            rom_address_out => s_rom_address,
            rom_page_out => s_rom_page
        );

    Waveform_ROM : entity work.SmartHouse_Waveform_ROM
        port map (
            page => s_rom_page,
            address => s_rom_address,
            duty_cycle => s_duty_cycle
        );

    Output_Unit : entity work.SmartHouse_Output_Unit
        port map (
            btn => btn, btn0 => btn0,
            state_in => s_state,
            led_pattern => s_led_pattern,
            direction => s_direction,
            alert_flash => s_alert_flash,
            emergency_flash => s_emergency_flash,
            pwm_count => s_pwm_count,
            duty_cycle => s_duty_cycle,
            emergency => s_emergency,
            led => led, rgb_r => rgb_r, rgb_g => rgb_g, rgb_b => rgb_b
        );
end Structural;