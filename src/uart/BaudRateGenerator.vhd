--------------------------------------------------------------------------------
-- Baud rate generator.
-- o_baudTick is '1' for one i_clock cycle per bit period. It is a clock enable,
-- so the whole UART runs on the system clock.
--
--   baud rate = g_maxBaud / 2**i_SEL
--   000: 38400   001: 19200   010: 9600   011: 4800
--   100:  2400   101:  1200   110:  600   111:  300
--------------------------------------------------------------------------------
LIBRARY ieee;
USE ieee.std_logic_1164.ALL;
USE ieee.numeric_std.ALL;

ENTITY BaudRateGenerator IS
    GENERIC(
        g_clockHz : POSITIVE := 50000000;
        g_maxBaud : POSITIVE := 38400);
    PORT(
        i_resetBar : IN  STD_LOGIC;
        i_clock    : IN  STD_LOGIC;
        i_SEL      : IN  STD_LOGIC_VECTOR(2 downto 0);
        o_baudTick : OUT STD_LOGIC);
END BaudRateGenerator;

ARCHITECTURE rtl OF BaudRateGenerator IS
    SIGNAL int_tick  : STD_LOGIC;
    SIGNAL int_count : UNSIGNED(6 downto 0);
    SIGNAL int_carry : STD_LOGIC_VECTOR(7 downto 0);

    COMPONENT tick_gen IS
        GENERIC(g_divisor : POSITIVE);
        PORT(
            i_resetBar : IN  STD_LOGIC;
            i_clock    : IN  STD_LOGIC;
            o_tick     : OUT STD_LOGIC);
    END COMPONENT;
BEGIN

-- Tick at the highest baud rate, rounded to the nearest divisor
prescaler: tick_gen
    GENERIC MAP(g_divisor => (g_clockHz + g_maxBaud / 2) / g_maxBaud)
    PORT MAP(i_resetBar => i_resetBar,
             i_clock => i_clock,
             o_tick => int_tick);

    PROCESS(i_resetBar, i_clock)
    BEGIN
        IF i_resetBar = '0' THEN
            int_count <= (others => '0');
        ELSIF rising_edge(i_clock) THEN
            IF int_tick = '1' THEN
                int_count <= int_count + 1;
            END IF;
        END IF;
    END PROCESS;

    -- int_carry(n) is '1' once every 2**n prescaler ticks
    int_carry(0) <= int_tick;
carry: FOR i IN 1 TO 7 GENERATE
    int_carry(i) <= int_carry(i-1) and int_count(i-1);
END GENERATE;

    o_baudTick <= int_carry(to_integer(unsigned(i_SEL)));

END rtl;
