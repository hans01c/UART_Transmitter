# Program Structure and Flow

Everything below is taken from the VHDL in [`src/`](../src) and the top-level schematic
[`quartus/schematics/lab3.bdf`](../quartus/schematics/lab3.bdf).
The state machines are described in [fsm.md](fsm.md).

## 1. Module hierarchy

```mermaid
flowchart LR
    lab3["lab3.bdf<br/>(top-level schematic)"]
    lab3 --> top["top<br/>traffic light controller"]
    lab3 --> ufsm["UART_FSM<br/>message sequencer"]
    lab3 --> uart["UART<br/>transmitter"]

    top --> deb["debouncer_2"]
    top --> tfsm["fsm<br/>light states"]
    top --> cnt["counter_4bit_en"]
    top --> tim["timer_o"]
    top --> cmp["fourBitComparator"]
    top --> m24["mux2to1_4"]
    top --> tick["tick_gen x2<br/>1 s and 10 ms"]
    cmp --> obc["oneBitComparator x4"]

    uart --> dec["mux4to1_8 + mux2to1_8<br/>address decoder"]
    uart --> regs["TDR / SCSR / SCCR"]
    uart --> tsr["TSR<br/>9-bit shift register"]
    uart --> ctl["tsrControl"]
    uart --> brg["BaudRateGenerator"]
    tsr --> m41["fourtoonemux x9"]
    ctl --> cnt2["counter_4bit_en"]
    brg --> pre["tick_gen"]
```

The flip-flops `enARdFF_2` (resets to 0) and `enARdFF_2_rr` (resets to 1) are used by
almost every sequential block and are left out of the diagram.

## 2. System data path

```mermaid
flowchart LR
    pins["clk, resetbar, pbs<br/>sw1, sw2"] --> top["top<br/>traffic light controller"]
    top --> lights["MSTL, SSTL<br/>light outputs"]
    top -- "o_state" --> ufsm["UART_FSM"]
    ufsm -- "o_A, o_R, o_TR" --> uart["UART"]
    ufsm -- "character, 8 bits" --> uart
    uart -- "SCSR, bit 7 = TDRE" --> ufsm
    uart --> txd["TxD"]
```

## 3. Inside the UART

```mermaid
flowchart LR
    din["i_databus"] --> m2["mux2to1_8<br/>select: i_R"]
    m4["mux4to1_8<br/>select: i_A"] --> m2
    m2 --> bus(("data bus"))
    bus --> dout["o_databus"]
    bus --> TDR["TDR"]
    bus -. "write to TDR clears TDRE" .-> SCSR["SCSR"]
    bus --> SCCR["SCCR"]
    SCSR --> m4
    SCCR --> m4
    TDR -- "data + start bit" --> TSR["TSR"]
    TSR --> TxD["TxD"]
    SCSR -- "TDRE" --> CTL["tsrControl"]
    CTL -- "load / shift" --> TSR
    CTL -- "set TDRE" --> SCSR
    SCCR -- "SEL" --> BRG["BaudRateGenerator"]
    BRG -- "bit tick" --> TSR
    BRG -- "bit tick" --> CTL
```

Every register runs on the system clock. The baud rate generator produces a one-clock-wide enable
(the bit tick) that tells `TSR` and `tsrControl` when to advance.

| `i_A` | `i_R` | Action |
|---|---|---|
| `00` | 0 | Load `TDR` from the bus |
| `00` | 1 | Read zeros (there is no receiver) |
| `01` | 1 | Read `SCSR` |
| `1x` | 0 | Load `SCCR` from the bus |
| `1x` | 1 | Read `SCCR` |

## 4. Program flow

The message for the current light state is sent over and over.

```mermaid
flowchart TD
    rst(["Reset"]) --> pick["Read light state i_LS"]
    pick --> msg["Select message<br/>00: Mg_Sr<br/>01: My_Sr<br/>10: Mr_Sg<br/>11: Mr_Sy"]
    msg --> poll["Read SCSR"]
    poll --> ready{"TDRE = 1?"}
    ready -- "no" --> poll
    ready -- "yes" --> wr["Write next character to TDR<br/>TDRE is cleared"]
    wr --> tx["tsrControl loads TSR, sets TDRE,<br/>shifts out start, 8 data, stop"]
    wr --> last{"6th character<br/>(carriage return) written?"}
    last -- "no" --> poll
    last -- "yes" --> pick
    tx -. "TDRE = 1" .-> ready
```

## 5. Timing

| Item | Value | Set by |
|---|---|---|
| System clock | 50 MHz | `g_clockHz` in `UART` |
| Default baud rate | 38400 (actual 38402) | `SCCR` bits 2 to 0 = `000` after reset |
| Other baud rates | 38400 / 2^SEL, down to 300 | Write `SCCR` |
| Frame | 8 data bits, no parity, 1 stop bit | `tsrControl` |
| Counter step | 1 s | `g_secondDivisor` in `top` |
| Car sensor sampling | 10 ms | `g_debounceDivisor` in `top` |

`UART_FSM` does not write `SCCR`, so the board always uses the default baud rate.

`TxD` is assigned to `PIN_G9`, the DE2-115 RS-232 connector, which has its own level shifter.
To use an external MAX232 on the expansion header instead, change that pin in `lab3.qsf`.

## 6. Simulation

[`sim/tb_uart_transmitter.vhd`](../sim/tb_uart_transmitter.vhd) checks itself and ends with
`TEST PASSED` or `TEST FAILED`. Run it from `sim/` with Questa or ModelSim:

```text
vsim -c -do run.do
```

The `.vwf` files in `sim/waveforms/` are from the original 2023 design, which had different timing.
