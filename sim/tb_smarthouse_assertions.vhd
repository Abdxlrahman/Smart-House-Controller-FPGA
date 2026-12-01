library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity Course_simulation is
end Course_simulation;

architecture Behavioral of Course_simulation is

    -- Component Declaration
    component SmartHouse_Controller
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
    end component;

    -- Testbench Signals
    signal tb_clk  : STD_LOGIC := '0';
    signal tb_btn0 : STD_LOGIC := '0';
    signal tb_btn  : STD_LOGIC_VECTOR(3 downto 1) := "000";
    signal tb_sw   : STD_LOGIC_VECTOR(3 downto 0) := "0000";

    signal tb_led   : STD_LOGIC_VECTOR(3 downto 0);
    signal tb_rgb_r : STD_LOGIC;
    signal tb_rgb_g : STD_LOGIC;
    signal tb_rgb_b : STD_LOGIC;

    -- 125 MHz Clock
    constant clk_period : time := 8 ns;

begin

    -- Unit Under Test (small divider values so simulation is fast)
    uut: SmartHouse_Controller
        generic map (
            CLK_DIV_NORMAL     => 8,
            CLK_DIV_HIGH       => 3,
            CLK_DIV_ALERT      => 6,
            CLK_DIV_ROM_NORMAL => 8,
            CLK_DIV_ROM_HIGH   => 3
        )
        port map (
            clk   => tb_clk,
            btn0  => tb_btn0,
            btn   => tb_btn,
            sw    => tb_sw,
            led   => tb_led,
            rgb_r => tb_rgb_r,
            rgb_g => tb_rgb_g,
            rgb_b => tb_rgb_b
        );

    -- Clock Generation
    clk_process : process
    begin
        tb_clk <= '0';
        wait for clk_period / 2;
        tb_clk <= '1';
        wait for clk_period / 2;
    end process;

    -- Test Stimulus
    stim_process : process

        -- Advance a selected number of clock cycles
        procedure tick(n : positive) is
        begin
            for i in 1 to n loop
                wait until rising_edge(tb_clk);
            end loop;
            wait for 1 ns;
        end procedure;

    begin

        -- Test 1: Initial Master Reset
        tb_btn0 <= '1';
        tb_btn  <= "000";
        tb_sw   <= "0000";

        wait for 2 ns;

        assert tb_led = "0000"
            report "Initial reset failed"
            severity error;

        assert tb_rgb_r = '0' and
               tb_rgb_g = '0' and
               tb_rgb_b = '0'
            report "Reset RGB failed"
            severity error;

        tick(2);
        tb_btn0 <= '0';

        -- Test 2: HVAC Ring Counter
        tick(8);

        assert tb_led = "0010"
            report "HVAC first shift failed"
            severity error;

        tick(8);

        assert tb_led = "0100"
            report "HVAC second shift failed"
            severity error;

        tick(8);

        assert tb_led = "1000"
            report "HVAC third shift failed"
            severity error;

        tick(8);

        assert tb_led = "0001"
            report "HVAC wraparound failed"
            severity error;

        -- Test 3: Individual Manual Override
        tb_btn(2) <= '1';
        wait for 1 ns;

        assert tb_led(2) = '1'
            report "BTN2 override failed"
            severity error;

        tb_btn(2) <= '0';
        wait for 1 ns;

        -- Test 4: Scanner Mode
        tb_sw <= "0001";
        tick(1);

        assert tb_led = "0001"
            report "Scanner initialization failed"
            severity error;

        tick(8);

        assert tb_led = "0010"
            report "Scanner first shift failed"
            severity error;

        tick(8);

        assert tb_led = "0100"
            report "Scanner second shift failed"
            severity error;

        tick(8);

        assert tb_led = "1000"
            report "Scanner third shift failed"
            severity error;

        tick(8);

        assert tb_led = "0100"
            report "Scanner reverse shift failed"
            severity error;

        -- Test 5: High Speed
        tb_sw <= "0101";
        tick(3);

        assert tb_led = "0010"
            report "High speed scanner failed"
            severity error;

        -- Test 6: Welcome Gamma Mode
        tb_sw <= "0010";
        tick(2);

        assert tb_led = "1111"
            report "Welcome LEDs failed"
            severity error;

        assert tb_rgb_g = '0' and
               tb_rgb_b = '0'
            report "Welcome RGB output failed"
            severity error;

        tick(35);

        -- Test 7: Welcome Linear Mode
        tb_sw <= "1010";
        tick(35);

        assert tb_led = "1111"
            report "Linear Welcome mode failed"
            severity error;

        -- Test 8: Alert Mode
        tb_sw <= "0011";
        tick(2);

        assert
            (tb_led = "1111" and tb_rgb_r = '0') or
            (tb_led = "0000" and tb_rgb_r = '1')
            report "Alert anti-phase failed"
            severity error;

        tick(6);

        assert
            (tb_led = "1111" and tb_rgb_r = '0') or
            (tb_led = "0000" and tb_rgb_r = '1')
            report "Alert flash failed"
            severity error;

        -- Test 9: Emergency Interlock in Scanner
        tb_btn0 <= '1';
        tb_sw   <= "0001";

        tick(2);
        tb_btn0 <= '0';

        tick(1);
        tick(8);

        assert tb_led = "0010"
            report "Pre-emergency scanner failed"
            severity error;

        -- Press BTN1, BTN2 and BTN3 together
        tb_btn <= "111";
        wait for 1 ns;

        assert tb_led = "0000"
            report "Emergency did not disable user LEDs"
            severity error;

        assert tb_rgb_r = '1' and
               tb_rgb_g = '0' and
               tb_rgb_b = '0'
            report "Emergency initial RGB failed"
            severity error;

        tick(6);

        assert tb_led = "0000"
            report "User LEDs active during emergency"
            severity error;

        assert tb_rgb_r = '0'
            report "Emergency Red did not toggle OFF"
            severity error;

        assert tb_rgb_g = '0' and
               tb_rgb_b = '0'
            report "Emergency Green/Blue must stay OFF"
            severity error;

        tick(6);

        assert tb_led = "0000"
            report "Emergency LED shutdown failed"
            severity error;

        assert tb_rgb_r = '1'
            report "Emergency Red did not toggle ON"
            severity error;

        -- Test 10: Normal Operation Resumes
        tb_btn <= "000";
        wait for 1 ns;

        assert tb_led = "0010"
            report "Scanner did not restore paused position"
            severity error;

        assert tb_rgb_b = '1'
            report "Scanner RGB did not recover"
            severity error;

        tick(8);

        assert tb_led = "0100"
            report "Scanner did not resume counting"
            severity error;

        -- Test 11: Emergency Works in Welcome Mode
        tb_sw <= "0010";
        tick(2);

        assert tb_led = "1111"
            report "Welcome setup failed"
            severity error;

        tb_btn <= "111";
        wait for 1 ns;

        assert tb_led = "0000"
            report "Welcome emergency shutdown failed"
            severity error;

        assert tb_rgb_r = '1' and
               tb_rgb_g = '0' and
               tb_rgb_b = '0'
            report "Welcome emergency RGB failed"
            severity error;

        tick(6);

        assert tb_rgb_r = '0'
            report "Welcome emergency flash failed"
            severity error;

        tb_btn <= "000";
        wait for 1 ns;

        assert tb_led = "1111"
            report "Welcome mode did not recover"
            severity error;

        -- Test 12: Master Reset During Emergency
        tb_btn <= "111";
        wait for 1 ns;

        tb_btn0 <= '1';
        wait for 1 ns;

        assert tb_led = "0000"
            report "Master reset LEDs failed"
            severity error;

        assert tb_rgb_r = '0' and
               tb_rgb_g = '0' and
               tb_rgb_b = '0'
            report "Master reset priority failed"
            severity error;

        tick(2);

        tb_btn  <= "000";
        tb_btn0 <= '0';

        report "ALL TESTS COMPLETED" severity note;

        wait;

    end process;

end Behavioral;