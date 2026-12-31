--------------------------------------------------------------------------------
-- Self-checking testbench. From sim/, run:  vsim -c -do run.do
--
-- System test: top + UART_FSM + UART, wired like quartus/schematics/lab3.bdf.
--   * TxD idles high after reset
--   * every frame is well formed and no character is lost or repeated
--   * all four messages arrive, each matching the lights when it was chosen
--   * the lights obey the car sensor, SW1, SW2 and the yellow timer
-- UART test: a second UART driven directly through its registers.
--   * a byte is sent exactly once, and the UART still works after an idle gap
--   * queued bytes are sent back to back
--   * SCCR changes the baud rate and can be read back
--------------------------------------------------------------------------------
LIBRARY ieee;
USE ieee.std_logic_1164.ALL;
USE ieee.numeric_std.ALL;
USE std.env.ALL;

ENTITY tb_uart_transmitter IS
END ENTITY;

ARCHITECTURE sim OF tb_uart_transmitter IS

    CONSTANT c_clk    : TIME := 20 ns;                -- 50 MHz
    CONSTANT c_bit    : TIME := 1302 * c_clk;         -- 38400 baud
    CONSTANT c_second : POSITIVE := 50000;            -- shortened "second" (1 ms)
    CONSTANT c_sw1    : NATURAL := 2;
    CONSTANT c_sw2    : NATURAL := 5;

    TYPE t_naturals IS ARRAY(NATURAL RANGE <>) OF NATURAL;

    SIGNAL clk, resetBar : STD_LOGIC := '0';
    SIGNAL errors : t_naturals(0 TO 3) := (others => 0);  -- one entry per process
    SIGNAL lightsDone, uartDone : BOOLEAN := FALSE;

    -- System under test
    SIGNAL pbs : STD_LOGIC := '0';
    SIGNAL R, TR, TxD, topClk : STD_LOGIC;
    SIGNAL A, state : STD_LOGIC_VECTOR(1 downto 0);
    SIGNAL fsmBus, uartBus : STD_LOGIC_VECTOR(7 downto 0);
    SIGNAL MSTL, SSTL : STD_LOGIC_VECTOR(2 downto 0);
    SIGNAL timer : STD_LOGIC_VECTOR(3 downto 0);
    SIGNAL chosen : t_naturals(0 TO 255) := (others => 0);   -- light state per message
    SIGNAL received : t_naturals(0 TO 3) := (others => 0);   -- messages per light state

    -- Stand-alone UART
    SIGNAL u_R, u_TR : STD_LOGIC := '1';
    SIGNAL u_TxD : STD_LOGIC;
    SIGNAL u_A : STD_LOGIC_VECTOR(1 downto 0) := "01";
    SIGNAL u_in, u_out : STD_LOGIC_VECTOR(7 downto 0) := (others => '0');

    FUNCTION expected(light, i : NATURAL) RETURN NATURAL IS
        TYPE t_text IS ARRAY(0 TO 3) OF STRING(1 TO 5);
        CONSTANT c_text : t_text := ("Mg_Sr", "My_Sr", "Mr_Sg", "Mr_Sy");
    BEGIN
        IF i = 5 THEN
            RETURN 13;                                -- carriage return
        END IF;
        RETURN CHARACTER'POS(c_text(light)(i + 1));
    END FUNCTION;

    PROCEDURE check(ok : BOOLEAN; msg : STRING; SIGNAL count : INOUT NATURAL) IS
    BEGIN
        IF not ok THEN
            REPORT msg SEVERITY ERROR;
            count <= count + 1;
            WAIT FOR 0 ns;
        END IF;
    END PROCEDURE;

    -- Receives one 8N1 frame. Each bit is sampled near both ends, so a wrong baud
    -- rate shows up as a bit that changes. Returns shortly before the stop bit ends.
    PROCEDURE receive(SIGNAL line : IN STD_LOGIC; bitTime : TIME;
                      data : OUT NATURAL; ok : OUT BOOLEAN) IS
        VARIABLE frame : STD_LOGIC_VECTOR(9 downto 0);
        VARIABLE stable : BOOLEAN := TRUE;
    BEGIN
        WAIT UNTIL falling_edge(line);
        FOR i IN 0 TO 9 LOOP
            WAIT FOR bitTime / 10;
            frame(i) := line;
            WAIT FOR bitTime * 8 / 10;
            stable := stable and line = frame(i);
            IF i < 9 THEN
                WAIT FOR bitTime / 10;
            END IF;
        END LOOP;
        data := to_integer(UNSIGNED(frame(8 downto 1)));
        ok := stable and frame(0) = '0' and frame(9) = '1';
    END PROCEDURE;

BEGIN

    clk <= not clk AFTER c_clk / 2;
    resetBar <= '1' AFTER 105 ns;

------------------------------------------------------------------ system test
dut_top: ENTITY work.top
    GENERIC MAP(g_secondDivisor => c_second, g_debounceDivisor => 1000)
    PORT MAP(i_clk => clk, i_resetbar => resetBar, i_pbs => pbs,
             i_sw1 => STD_LOGIC_VECTOR(to_unsigned(c_sw1, 4)),
             i_sw2 => STD_LOGIC_VECTOR(to_unsigned(c_sw2, 4)),
             o_MST => MSTL, o_SST => SSTL, o_timer_out => timer,
             o_state => state, o_clk => topClk);

dut_fsm: ENTITY work.UART_FSM
    PORT MAP(i_LS => state, i_resetBar => resetBar, i_clock => topClk,
             o_A => A, o_R => R, o_TR => TR,
             i_databus => uartBus, o_databus => fsmBus);

dut_uart: ENTITY work.UART
    PORT MAP(i_resetBar => resetBar, i_clk => topClk, i_A => A, i_R => R, i_TR => TR,
             i_databus => fsmBus, o_databus => uartBus, o_TxD => TxD);

-- UART_FSM picks a message in S0, the clock cycle after each sixth write.
-- Message 0 is picked right after reset, in light state 0.
record_choice: PROCESS(clk)
        VARIABLE writes, n : NATURAL := 0;
        VARIABLE inS0 : BOOLEAN := FALSE;
    BEGIN
        IF rising_edge(clk) and resetBar = '1' THEN
            IF inS0 THEN
                n := n + 1;
                chosen(n) <= to_integer(UNSIGNED(state));
            END IF;
            inS0 := FALSE;
            IF R = '0' THEN
                writes := writes + 1;
                inS0 := writes mod 6 = 0;
            END IF;
        END IF;
    END PROCESS;

check_messages: PROCESS
        VARIABLE n, got, want : NATURAL := 0;
        VARIABLE ok : BOOLEAN;
    BEGIN
        WAIT FOR 50 ns;
        check(TxD = '1', "TxD is not high during reset", errors(0));
        LOOP
            FOR i IN 0 TO 5 LOOP
                receive(TxD, c_bit, got, ok);
                want := expected(chosen(n), i);
                check(ok, "Malformed frame on TxD", errors(0));
                check(got = want, "Message " & INTEGER'IMAGE(n) & ", character "
                      & INTEGER'IMAGE(i) & ": got " & INTEGER'IMAGE(got)
                      & ", expected " & INTEGER'IMAGE(want), errors(0));
            END LOOP;
            received(chosen(n)) <= received(chosen(n)) + 1;
            n := n + 1;
        END LOOP;
    END PROCESS;

check_lights: PROCESS
        TYPE t_lights IS ARRAY(0 TO 3) OF STD_LOGIC_VECTOR(5 downto 0);
        -- main red, yellow, green, side red, yellow, green
        CONSTANT c_lights : t_lights := ("001100", "010100", "100001", "100010");
        CONSTANT c_seconds : t_naturals(0 TO 3) := (c_sw1 + 1, 4, c_sw2 + 1, 4);
        VARIABLE start : TIME;
        VARIABLE s : NATURAL;
    BEGIN
        -- No car: main street stays green, even after the counter reaches its end
        WAIT FOR 37 * c_second * c_clk / 2;
        check(state = "00" and state'STABLE(18 * c_second * c_clk),
              "Lights changed without a car", errors(1));
        check(timer = "1111", "Counter did not stop at 15", errors(1));
        pbs <= '1';
        WAIT ON state FOR 2 * c_second * c_clk;
        check(state = "01", "Lights did not react to the car", errors(1));
        -- Car present: check order, lights and duration for a full cycle and more
        FOR i IN 1 TO 6 LOOP
            s := i mod 4;
            start := now;
            WAIT FOR 1 us;
            check(state = STD_LOGIC_VECTOR(to_unsigned(s, 2)), "Wrong light order", errors(1));
            check((MSTL & SSTL) = c_lights(s), "Wrong lights", errors(1));
            WAIT ON state FOR 20 * c_second * c_clk;
            check(now - start = c_seconds(s) * c_second * c_clk,
                  "Light state " & INTEGER'IMAGE(s) & " lasted " & TIME'IMAGE(now - start), errors(1));
        END LOOP;
        lightsDone <= TRUE;
        WAIT;
    END PROCESS;

-------------------------------------------------------------------- UART test
unit_uart: ENTITY work.UART
    PORT MAP(i_resetBar => resetBar, i_clk => clk, i_A => u_A, i_R => u_R, i_TR => u_TR,
             i_databus => u_in, o_databus => u_out, o_TxD => u_TxD);

drive_uart: PROCESS
        PROCEDURE write(addr : STD_LOGIC_VECTOR(1 downto 0); data : NATURAL) IS
        BEGIN
            WAIT UNTIL falling_edge(clk);
            u_A <= addr; u_R <= '0';
            u_in <= STD_LOGIC_VECTOR(to_unsigned(data, 8));
            WAIT UNTIL falling_edge(clk);
            u_A <= "01"; u_R <= '1';                  -- back to reading SCSR
            WAIT UNTIL falling_edge(clk);
        END PROCEDURE;
        VARIABLE start : TIME;
    BEGIN
        WAIT UNTIL resetBar = '1';
        WAIT UNTIL falling_edge(clk);
        check(u_out = "10000000", "TDRE is not set after reset", errors(2));

        -- One byte, then silence: it must not be repeated
        write("00", 16#A5#);
        check(u_out = "00000000", "TDRE is not cleared by a write", errors(2));
        WAIT UNTIL falling_edge(u_TxD);
        WAIT FOR 9.5 * c_bit;
        check(u_out(7) = '1', "TDRE is not set after the byte is taken", errors(2));
        WAIT FOR 30 * c_bit;
        check(u_TxD = '1' and u_TxD'STABLE(30 * c_bit), "TxD is not idle", errors(2));

        -- Two bytes queued after the idle gap: frames are exactly 10 bits apart
        write("00", 16#00#);
        WAIT UNTIL falling_edge(u_TxD);
        start := now;
        WAIT FOR c_bit;
        write("00", 16#FF#);
        WAIT UNTIL falling_edge(u_TxD);
        check(now - start = 10 * c_bit, "Frames are not back to back", errors(2));
        WAIT FOR 12 * c_bit;

        -- 9600 baud: 0x55 toggles TxD at every bit
        write("10", 2);
        u_A <= "10";
        WAIT UNTIL falling_edge(clk);
        check(u_out = "00000010", "SCCR read-back is wrong", errors(2));
        write("00", 16#55#);
        WAIT UNTIL falling_edge(u_TxD);
        FOR i IN 1 TO 9 LOOP
            start := now;
            WAIT ON u_TxD FOR 10 * c_bit;
            check(now - start = 4 * c_bit, "Wrong bit time at 9600 baud", errors(2));
        END LOOP;
        WAIT FOR 8 * c_bit;
        uartDone <= TRUE;
        WAIT;
    END PROCESS;

receive_uart: PROCESS
        CONSTANT c_bytes : t_naturals(0 TO 2) := (16#A5#, 16#00#, 16#FF#);
        VARIABLE got : NATURAL;
        VARIABLE ok : BOOLEAN;
    BEGIN
        FOR i IN c_bytes'RANGE LOOP
            receive(u_TxD, c_bit, got, ok);
            check(ok and got = c_bytes(i), "UART test byte " & INTEGER'IMAGE(i)
                  & ": got " & INTEGER'IMAGE(got), errors(3));
        END LOOP;
        receive(u_TxD, 4 * c_bit, got, ok);
        check(ok and got = 16#55#, "UART test byte at 9600 baud is wrong", errors(3));
        WAIT;
    END PROCESS;

---------------------------------------------------------------------- summary
finish: PROCESS
        VARIABLE total : NATURAL;
    BEGIN
        WAIT UNTIL lightsDone and uartDone FOR 100 ms;
        total := errors(0) + errors(1) + errors(2) + errors(3);
        IF not (lightsDone and uartDone) THEN
            REPORT "Timeout" SEVERITY ERROR;
            total := total + 1;
        END IF;
        FOR s IN received'RANGE LOOP
            REPORT "Light state " & INTEGER'IMAGE(s) & ": "
                 & INTEGER'IMAGE(received(s)) & " messages received";
            IF received(s) = 0 THEN
                REPORT "A message was never received" SEVERITY ERROR;
                total := total + 1;
            END IF;
        END LOOP;
        IF total = 0 THEN
            REPORT "TEST PASSED";
        ELSE
            REPORT "TEST FAILED, errors: " & INTEGER'IMAGE(total) SEVERITY ERROR;
        END IF;
        stop;
        WAIT;
    END PROCESS;

END ARCHITECTURE;
