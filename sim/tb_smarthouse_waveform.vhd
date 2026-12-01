library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity tb_smart_house is
end tb_smart_house;

architecture Behavioral of tb_smart_house is

    signal clk   : STD_LOGIC := '0';
    signal btn0  : STD_LOGIC := '0';
    signal btn   : STD_LOGIC_VECTOR(3 downto 1) := "000";
    signal sw    : STD_LOGIC_VECTOR(3 downto 0) := "0000";
    signal led   : STD_LOGIC_VECTOR(3 downto 0);
    signal rgb_r : STD_LOGIC;
    signal rgb_g : STD_LOGIC;
    signal rgb_b : STD_LOGIC;

    constant clk_period : time := 8 ns;  -- 125 MHz

begin

    uut : entity work.SmartHouse_Controller
        generic map (
            CLK_DIV_NORMAL     => 100,
            CLK_DIV_HIGH       => 40,
            CLK_DIV_ALERT      => 200,
            CLK_DIV_ROM_NORMAL => 128,
            CLK_DIV_ROM_HIGH   => 32
        )
        port map (
            clk => clk, btn0 => btn0, btn => btn, sw => sw,
            led => led, rgb_r => rgb_r, rgb_g => rgb_g, rgb_b => rgb_b
        );

    clk_process : process
    begin
        clk <= '0'; wait for clk_period / 2;
        clk <= '1'; wait for clk_period / 2;
    end process;

    stim : process
    begin
        -- Reset
        btn0 <= '1';
        wait for 100 ns;
        btn0 <= '0';

        -- HVAC ring counter
        sw <= "0000";
        wait for 3 us;

        -- Scanner
        sw <= "0001";
        wait for 4 us;

        -- Welcome, gamma ROM (PWM ramps up and down)
        sw <= "0010";
        wait for 30 us;

        -- Welcome, linear ROM
        sw <= "1010";
        wait for 15 us;

        -- Alert
        sw <= "0011";
        wait for 4 us;

        -- Emergency (all three buttons)
        btn <= "111";
        wait for 3 us;
        btn <= "000";
        wait for 2 us;

        -- Master reset
        btn0 <= '1';
        wait for 500 ns;
        btn0 <= '0';

        wait;
    end process;

end Behavioral;