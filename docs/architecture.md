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
    top --> cnt["counter_4bit x2"]
    top --> tim["timer_o"]
    top --> cmp["fourBitComparator"]
    top --> m24["mux2to1_4"]
    top --> div["clk_div<br/>(outputs unused)"]
    cmp --> obc["oneBitComparator x4"]

    uart --> dec["mux4to1_8 + mux2to1_8<br/>address decoder"]
    uart --> regs["TDR / SCSR / SCCR"]
    uart --> tsr["TSR<br/>9-bit shift register"]
    uart --> ctl["tsrControl"]
    uart --> brg["BaudRateGenerator"]
    tsr --> m41["fourtoonemux x9"]
    ctl --> cnt2["counter_4bit"]
```

The flip-flops `enARdFF_2` (resets to 0) and `enARdFF_2_rr` (resets to 1) are used by
almost every sequential block and are left out of the diagram.

## 2. System data path

```mermaid
flowchart LR
    pins["clk, resetbar, pbs<br/>sw1, sw2"] --> top["top<br/>traffic light controller"]
    top --> lights["MSTL, SSTL<br/>light outputs"]
    top -. "o_state (not driven, see section 5)" .-> ufsm["UART_FSM"]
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
    bus --> SCSR["SCSR"]
    bus --> SCCR["SCCR"]
    SCSR --> m4
    SCCR --> m4
    TDR -- "data + start bit" --> TSR["TSR"]
    TSR --> TxD["TxD"]
    SCSR -- "TDRE" --> CTL["tsrControl"]
    CTL -- "load / shift" --> TSR
    CTL -- "set TDRE" --> SCSR
    SCCR -- "SEL" --> BRG["BaudRateGenerator"]
    BRG -- "baud clock" --> TDR
    BRG -- "baud clock" --> TSR
    BRG -- "baud clock" --> CTL
```

`SCSR` and `SCCR` run on the system clock; `TDR`, `TSR` and `tsrControl` run on the baud clock.

| `i_A` | `i_R` | Action |
|---|---|---|
| `00` | 0 | Load `TDR` from the bus |
| `00` | 1 | Read zeros (there is no receiver) |
| `01` | 1 | Read `SCSR` |
| `1x` | 1 | Read `SCCR` |

## 4. Program flow

This is the intended sequence for one message.

```mermaid
flowchart TD
    rst(["Reset"]) --> pick["Read light state i_LS"]
    pick --> msg["Select message<br/>00: Mg_Sr<br/>01: My_Sr<br/>10: Mr_Sg<br/>11: Mr_Sy"]
    msg --> poll["Read SCSR"]
    poll --> ready{"TDRE = 1?"}
    ready -- "no" --> poll
    ready -- "yes" --> wr["Write next character to TDR<br/>TDRE is cleared"]
    wr --> tx["tsrControl loads TSR, sets TDRE,<br/>shifts out start, 8 data, stop"]
    wr --> last{"6th character<br/>(line feed) written?"}
    last -- "no" --> poll
    last -- "yes" --> pick
    tx -. "TDRE = 1" .-> ready
```

## 5. Known issues in the current VHDL

These were present before the repository was reorganized. The logic has not been changed.

1. **The message never follows the lights.** `top.vhd` does not connect `o_state` from `fsm`
   (or `o_timer_out`), so `i_LS` has no source. In a Quartus 25.1 synthesis (Cyclone V) this
   caused `UART_FSM`, `TDR` and `SCSR` to be optimized away entirely.
2. **Characters are lost.** `tsrControl` holds "set TDRE" for a whole baud period, and
   `UART_FSM` runs on the much faster system clock. It therefore passes through many characters
   while `TDR`, on the baud clock, captures few of them. An RTL simulation with `i_LS = 00`
   received a repeating `S`, `S`, line feed instead of `Mg_Sr`.
3. **The baud rate is higher than documented.** The generator divides the clock by
   164 x 2^SEL, and `SCCR` can never be loaded, so SEL stays `000`. That gives about 305 kbaud
   from the 50 MHz board clock, or 153.5 kbaud from 25.175 MHz, rather than 38,400.
4. **`TxD` has no pin assignment** in `lab3.qsf`.
5. **`tsrControl` can lock up** if `TDRE` is 0 while it is in S3; see [fsm.md](fsm.md#3-tsrcontrol-shift-register-control).
