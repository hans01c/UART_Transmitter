--------------------------------------------------------------------------------
-- Serial Communications Status Register.
-- Only TDRE (bit 7) is implemented; the other bits belong to the receiver and
-- read as '0'. TDRE is '1' after reset because TDR is empty.
--------------------------------------------------------------------------------
LIBRARY ieee;
USE ieee.std_logic_1164.ALL;

ENTITY SCSR IS
    PORT(
        i_resetBar  : IN  STD_LOGIC;
        i_clock     : IN  STD_LOGIC;
        i_setTDRE   : IN  STD_LOGIC;
        i_clearTDRE : IN  STD_LOGIC;
        o_Value     : OUT STD_LOGIC_VECTOR(7 downto 0));
END SCSR;

ARCHITECTURE rtl OF SCSR IS
    SIGNAL int_enable, int_d, int_TDRE : STD_LOGIC;

    COMPONENT enARdFF_2_rr
        PORT(
            i_resetBar,i_d,i_enable,i_clock:IN STD_LOGIC;
            o_q,o_qBar:OUT STD_LOGIC);
    END COMPONENT;
BEGIN

    -- Clear wins, so a byte written to TDR is never reported as already sent
    int_enable <= i_setTDRE or i_clearTDRE;
    int_d <= not i_clearTDRE;

msb: enARdFF_2_rr
    PORT MAP(
        i_resetBar => i_resetBar,
        i_d => int_d,
        i_enable => int_enable,
        i_clock => i_clock,
        o_q => int_TDRE
    );

    o_Value <= int_TDRE & "0000000";

END rtl;
