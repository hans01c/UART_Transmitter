--------------------------------------------------------------------------------
-- Clock-enable generator: o_tick is '1' for one i_clock cycle in every
-- g_divisor cycles. Use it as an enable, never as a clock.
--------------------------------------------------------------------------------
LIBRARY ieee;
USE ieee.std_logic_1164.ALL;

ENTITY tick_gen IS
    GENERIC(g_divisor : POSITIVE);
    PORT(
        i_resetBar : IN  STD_LOGIC;
        i_clock    : IN  STD_LOGIC;
        o_tick     : OUT STD_LOGIC);
END tick_gen;

ARCHITECTURE rtl OF tick_gen IS
    SIGNAL int_count : INTEGER RANGE 0 TO g_divisor - 1;
BEGIN

    PROCESS(i_resetBar, i_clock)
    BEGIN
        IF i_resetBar = '0' THEN
            int_count <= 0;
        ELSIF rising_edge(i_clock) THEN
            IF int_count = g_divisor - 1 THEN
                int_count <= 0;
            ELSE
                int_count <= int_count + 1;
            END IF;
        END IF;
    END PROCESS;

    o_tick <= '1' WHEN int_count = g_divisor - 1 ELSE '0';

END rtl;
