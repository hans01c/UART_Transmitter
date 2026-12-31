# Finite State Machines

The design has three state machines, all one-hot. See [architecture.md](architecture.md) for
how they fit together.

| FSM | File | Clock | Job |
|---|---|---|---|
| `UART_FSM` | [UART_FSM.vhd](../src/uart/UART_FSM.vhd) | system | Sends the characters of the debug message |
| `fsm` | [fsm.vhd](../src/traffic_light/fsm.vhd) | system | Sequences the traffic lights |
| `tsrControl` | [tsrControl.vhd](../src/uart/tsrControl.vhd) | baud | Loads and shifts `TSR` |

## 1. UART_FSM: message sequencer

S0 plus four branches of 12 states. `i_LS` picks the branch.

```mermaid
stateDiagram-v2
    [*] --> S0: reset
    S0 --> G1: LS = 00
    S0 --> G2: LS = 01
    S0 --> G3: LS = 10
    S0 --> G4: LS = 11
    state "S1 to S12: Mg_Sr + LF" as G1
    state "S13 to S24: My_Sr + LF" as G2
    state "S25 to S36: Mr_Sg + LF" as G3
    state "S37 to S48: Mr_Sy + LF" as G4
    G1 --> S0: S12 done
    G2 --> S0: S24 done
    G3 --> S0: S36 done
    G4 --> S0: S48 done
```

Every branch works the same way. This is the first one in full; for the others add 12, 24 or 36
to the state number.

```mermaid
stateDiagram-v2
    S0 --> S1: LS = 00
    S1 --> S1: TDRE = 0
    S1 --> S2: TDRE = 1
    S2 --> S3
    S3 --> S3: TDRE = 0
    S3 --> S4: TDRE = 1
    S4 --> S5
    S5 --> S5: TDRE = 0
    S5 --> S6: TDRE = 1
    S6 --> S7
    S7 --> S7: TDRE = 0
    S7 --> S8: TDRE = 1
    S8 --> S9
    S9 --> S9: TDRE = 0
    S9 --> S10: TDRE = 1
    S10 --> S11
    S11 --> S11: TDRE = 0
    S11 --> S12: TDRE = 1
    S12 --> S0
```

| State type | `o_A` | `o_R` | `o_TR` | Meaning |
|---|---|---|---|---|
| Odd (wait) | `01` | 1 | 1 | Read `SCSR` and wait for `TDRE = 1` |
| Even (write) | `00` | 0 | 0 | Put the character on the bus, load `TDR`, clear `TDRE` |
| S0 | `00` | 0 | 0 | Branch on `i_LS`; the bus is `0x00` |

Characters written, decoded from the `o_databus` equations:

| `i_LS` | 1st | 2nd | 3rd | 4th | 5th | 6th |
|---|---|---|---|---|---|---|
| `00` | S2 `M` 4D | S4 `g` E7 | S6 `_` 5F | S8 `S` 53 | S10 `r` 72 | S12 LF 0A |
| `01` | S14 `M` 4D | S16 `y` F9 | S18 `_` 5F | S20 `S` 53 | S22 `r` 72 | S24 LF 0A |
| `10` | S26 `M` 4D | S28 `r` 72 | S30 `_` 5F | S32 `S` 53 | S34 `g` E7 | S36 LF 0A |
| `11` | S38 `M` 4D | S40 `r` 72 | S42 `_` 5F | S44 `S` 53 | S46 `y` F9 | S48 LF 0A |

`g` and `y` are sent with bit 7 set (plain ASCII is 67 and 79). The last character is a line
feed (0A), while the project specification asks for a carriage return (0D).

## 2. fsm: traffic light controller

```mermaid
stateDiagram-v2
    [*] --> A: reset
    state "A: main green, side red" as A
    state "B: main yellow, side red" as B
    state "C: main red, side green" as C
    state "D: main red, side yellow" as D
    A --> B: SSCS and MSC
    B --> C: MST
    C --> D: SSC
    D --> A: SST
```

A state holds until its exit condition is true. Light vectors are red, yellow, green.

| State | `o_state` | `o_MSTL` | `o_SSTL` | Exit condition |
|---|---|---|---|---|
| A | `00` | `001` | `100` | Side-street button pressed and counter equals `sw1` |
| B | `01` | `010` | `100` | Yellow timer bits 1 and 0 both set |
| C | `10` | `100` | `001` | Counter equals `sw2` |
| D | `11` | `100` | `010` | Yellow timer bits 1 and 0 both set |

Both counters run freely: the `o_reset` output of `fsm` is not connected to them.

## 3. tsrControl: shift register control

```mermaid
stateDiagram-v2
    [*] --> S0: reset
    state "S0: idle" as S0
    state "S1: load TSR, set TDRE" as S1
    state "S2: shift" as S2
    state "S3: frame sent, nothing new" as S3
    S0 --> S0: TDRE = 1
    S0 --> S1: TDRE = 0
    S1 --> S2
    S2 --> S2: count is not 10
    S2 --> S1: count = 10, TDRE = 0
    S2 --> S3: count = 10, TDRE = 1
    S3 --> S1: TDRE = 1
```

| State | `i_s1 i_s0` | `TSR` | Sets `TDRE` |
|---|---|---|---|
| S0, S3 | `00` | Hold | No |
| S1 | `11` | Load `TDR` and start bit | Yes |
| S2 | `10` | Shift right, filling with 1 | No |

One frame takes 12 baud periods: 1 in S1 and 11 in S2.

Two properties of S3 to be aware of: with `TDRE = 1` it goes back to S1 and sends the old
character again, and with `TDRE = 0` no next state is defined, so every state bit becomes 0
and the machine stops until reset.
