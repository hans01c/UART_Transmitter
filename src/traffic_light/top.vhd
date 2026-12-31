--------------------------------------------------------------------------------
-- Traffic light controller.
-- Everything runs on i_clk. The light sequence advances on a 1 Hz enable and the
-- car sensor is sampled every 10 ms.
--------------------------------------------------------------------------------
LIBRARY ieee;
USE ieee.std_logic_1164.ALL;

ENTITY top IS
    GENERIC(
        g_secondDivisor   : POSITIVE := 50000000;  -- clocks per counter step (1 s)
        g_debounceDivisor : POSITIVE := 500000);   -- clocks per sensor sample (10 ms)
    PORT(
        i_clk,i_resetbar,i_pbs: IN STD_LOGIC;
        i_sw1,i_sw2: IN STD_LOGIC_VECTOR(3 downto 0);
        o_MST,o_SST: OUT STD_LOGIC_VECTOR(2 downto 0);
        o_timer_out: OUT STD_LOGIC_VECTOR(3 downto 0);
        o_state    : OUT STD_LOGIC_VECTOR(1 downto 0);
        o_clk      : OUT STD_LOGIC
        );
END ENTITY;

ARCHITECTURE rtl OF top IS

    SIGNAL int_second,int_sample,int_change,int_clear,int_count_en: STD_LOGIC;
    SIGNAL int_yellowDone,int_sideYellowDone,int_Debouncer: STD_LOGIC;
    SIGNAL int_GT,int_EQ,int_CounterExpired,int_S: STD_LOGIC;
    SIGNAL int_count,int_mux_out: STD_LOGIC_VECTOR(3 downto 0);

COMPONENT tick_gen IS
    GENERIC(g_divisor : POSITIVE);
    PORT(
        i_resetBar : IN  STD_LOGIC;
        i_clock    : IN  STD_LOGIC;
        o_tick     : OUT STD_LOGIC);
END COMPONENT;

COMPONENT fsm IS
    PORT(
        i_resetBar : IN STD_LOGIC;
        i_clock    : IN STD_LOGIC;
        i_enable   : IN STD_LOGIC;
        i_SSCS,i_MSC,i_MST,i_SSC,i_SST: IN STD_LOGIC;
        o_MSTL,o_SSTL : OUT STD_LOGIC_VECTOR(2 downto 0);
        o_set         : OUT STD_LOGIC_VECTOR(3 downto 0);
        o_state       : OUT STD_LOGIC_VECTOR(1 downto 0);
        o_reset,o_sw  : OUT STD_LOGIC);
END COMPONENT;

COMPONENT debouncer_2 IS
    PORT(
        i_resetBar : IN  STD_LOGIC;
        i_clock    : IN  STD_LOGIC;
        i_enable   : IN  STD_LOGIC;
        i_raw      : IN  STD_LOGIC;
        o_clean    : OUT STD_LOGIC);
END COMPONENT;

COMPONENT counter_4bit_en IS
    PORT(
        i_resetBar : IN  STD_LOGIC;
        i_clock    : IN  STD_LOGIC;
        i_enable   : IN  STD_LOGIC;
        i_clear    : IN  STD_LOGIC;
        o_count    : OUT STD_LOGIC_VECTOR(3 downto 0));
END COMPONENT;

COMPONENT fourBitComparator IS
    PORT(
        i_A, i_B          : IN    STD_LOGIC_VECTOR(3 DOWNTO 0);
        o_GT, o_LT, o_EQ  : OUT   STD_LOGIC
    );
END COMPONENT;

COMPONENT mux2to1_4 IS
    PORT(
        i_S:IN STD_LOGIC;
        i_a,i_b:IN STD_LOGIC_VECTOR(3 downto 0);
        o_O:OUT STD_LOGIC_VECTOR(3 downto 0));
END COMPONENT;

COMPONENT timer_o IS
    PORT(
        i_input: IN STD_LOGIC_VECTOR(3 downto 0);
        o_MST,o_SST : OUT STD_LOGIC);
END COMPONENT;

BEGIN

second_tick: tick_gen
    GENERIC MAP(g_divisor => g_secondDivisor)
    PORT MAP(i_resetBar => i_resetbar, i_clock => i_clk, o_tick => int_second);

sample_tick: tick_gen
    GENERIC MAP(g_divisor => g_debounceDivisor)
    PORT MAP(i_resetBar => i_resetbar, i_clock => i_clk, o_tick => int_sample);

debouncer: debouncer_2
    PORT MAP(
        i_resetBar => i_resetbar,
        i_clock => i_clk,
        i_enable => int_sample,
        i_raw => i_pbs,
        o_clean => int_Debouncer
    );

fsm_controller: fsm
    PORT MAP(
        i_resetBar => i_resetbar,
        i_clock => i_clk,
        i_enable => int_second,
        i_SSCS => int_Debouncer,
        i_MSC => int_CounterExpired,
        i_MST => int_yellowDone,
        i_SSC => int_CounterExpired,
        i_SST => int_sideYellowDone,
        o_sw => int_S,
        o_MSTL => o_MST,
        o_SSTL => o_SST,
        o_state => o_state,
        o_reset => int_change
    );

-- The counter restarts whenever the lights change. It stops at 15 instead of
-- wrapping, so a green light that has expired stays expired.
    int_clear <= int_second and int_change;
    int_count_en <= int_second and not (int_count(3) and int_count(2) and int_count(1) and int_count(0));

counter: counter_4bit_en
    PORT MAP(
        i_resetBar => i_resetbar,
        i_clock => i_clk,
        i_enable => int_count_en,
        i_clear => int_clear,
        o_count => int_count
    );

yellow_timer: timer_o
    PORT MAP(
        i_input => int_count,
        o_MST => int_yellowDone,
        o_SST => int_sideYellowDone
    );

mux: mux2to1_4
    PORT MAP(
        i_S => int_S,
        i_a => i_sw1,
        i_b => i_sw2,
        o_O => int_mux_out
    );

cmp: fourBitComparator
    PORT MAP(
        i_A => int_count,
        i_B => int_mux_out,
        o_GT => int_GT,
        o_EQ => int_EQ
    );

    int_CounterExpired <= int_GT or int_EQ;

    o_timer_out <= int_count;
    o_clk <= i_clk;

END ARCHITECTURE;
