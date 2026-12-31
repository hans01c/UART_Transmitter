--------------------------------------------------------------------------------
-- 4-bit counter with enable and synchronous clear.
-- i_clear has priority over i_enable.
--------------------------------------------------------------------------------
LIBRARY ieee;
USE ieee.std_logic_1164.ALL;

ENTITY counter_4bit_en IS
    PORT(
        i_resetBar : IN  STD_LOGIC;
        i_clock    : IN  STD_LOGIC;
        i_enable   : IN  STD_LOGIC;
        i_clear    : IN  STD_LOGIC;
        o_count    : OUT STD_LOGIC_VECTOR(3 downto 0));
END counter_4bit_en;

ARCHITECTURE rtl OF counter_4bit_en IS
    SIGNAL int_q, int_next, int_d : STD_LOGIC_VECTOR(3 downto 0);
    SIGNAL int_load : STD_LOGIC;

    COMPONENT enARdFF_2
        PORT(
            i_resetBar,i_d,i_enable,i_clock:IN STD_LOGIC;
            o_q,o_qBar:OUT STD_LOGIC);
    END COMPONENT;
BEGIN

    int_next(0) <= not int_q(0);
    int_next(1) <= int_q(1) xor int_q(0);
    int_next(2) <= int_q(2) xor (int_q(1) and int_q(0));
    int_next(3) <= int_q(3) xor (int_q(2) and int_q(1) and int_q(0));

    int_load <= i_enable or i_clear;

bits: FOR i IN 3 downto 0 GENERATE
    int_d(i) <= int_next(i) and not i_clear;
    reg: enARdFF_2
    PORT MAP(i_resetBar => i_resetBar,
             i_d => int_d(i),
             i_enable => int_load,
             i_clock => i_clock,
             o_q => int_q(i));
END GENERATE;

    o_count <= int_q;

END rtl;
