--------------------------------------------------------------------------------
-- Transmit shift register control. The state advances once per bit period.
--
--   S0 idle : TxD stays high until TDRE = '0' (TDR holds a byte)
--   S1 load : at the next tick TSR takes TDR and TDRE is set
--   S2 shift: nine shifts (8 data bits, then the stop bit)
--
-- S1 overlaps the stop bit, so back-to-back frames are exactly 10 bits long.
--------------------------------------------------------------------------------
LIBRARY ieee;
USE ieee.std_logic_1164.ALL;

ENTITY tsrControl IS
    PORT(
        clk      : IN  STD_LOGIC;
        reset    : IN  STD_LOGIC;                      -- active low
        i_tick   : IN  STD_LOGIC;                      -- one pulse per bit
        TDRE     : IN  STD_LOGIC;
        TDRE_set : OUT STD_LOGIC;                      -- one clock wide
        d_s      : OUT STD_LOGIC_VECTOR(2 downto 0);
        d_cnta   : OUT STD_LOGIC_VECTOR(3 downto 0);
        i_s0,i_s1: OUT STD_LOGIC
    );
END tsrControl;

ARCHITECTURE rtl OF tsrControl IS
    SIGNAL cnt_reg : STD_LOGIC_VECTOR(3 downto 0);
    SIGNAL last,S2,S1,S0,S2_next,S1_next,S0_next,cnt_en,cnt_clr : STD_LOGIC;

    COMPONENT enARdFF_2
        PORT(
            i_resetBar,i_d,i_enable,i_clock:IN STD_LOGIC;
            o_q,o_qBar:OUT STD_LOGIC);
    END COMPONENT;

    COMPONENT enARdFF_2_rr
        PORT(
            i_resetBar,i_d,i_enable,i_clock:IN STD_LOGIC;
            o_q,o_qBar:OUT STD_LOGIC);
    END COMPONENT;

    COMPONENT counter_4bit_en
        PORT(
            i_resetBar : IN  STD_LOGIC;
            i_clock    : IN  STD_LOGIC;
            i_enable   : IN  STD_LOGIC;
            i_clear    : IN  STD_LOGIC;
            o_count    : OUT STD_LOGIC_VECTOR(3 downto 0));
    END COMPONENT;

BEGIN

    last <= cnt_reg(3);                                -- count = 8: ninth shift

    S0_next <= (S0 and TDRE) or (S2 and last and TDRE);
    S1_next <= (S0 and not TDRE) or (S2 and last and not TDRE);
    S2_next <= S1 or (S2 and not last);

c_S0: enARdFF_2_rr PORT MAP(
        i_clock => clk, i_resetBar => reset, i_enable => i_tick,
        i_d => S0_next, o_q => S0);

c_S1: enARdFF_2 PORT MAP(
        i_clock => clk, i_resetBar => reset, i_enable => i_tick,
        i_d => S1_next, o_q => S1);

c_S2: enARdFF_2 PORT MAP(
        i_clock => clk, i_resetBar => reset, i_enable => i_tick,
        i_d => S2_next, o_q => S2);

    cnt_en  <= i_tick and S2;
    cnt_clr <= i_tick and S1;

c_CNT: counter_4bit_en PORT MAP(
        i_resetBar => reset, i_clock => clk,
        i_enable => cnt_en, i_clear => cnt_clr, o_count => cnt_reg);

    i_s0 <= S1;
    i_s1 <= S1 or S2;
    TDRE_set <= S1 and i_tick;
    d_s <= S2 & S1 & S0;
    d_cnta <= cnt_reg;

END rtl;
