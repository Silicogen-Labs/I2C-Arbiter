# I²C Controller Architecture

**Document Purpose**: Define the complete microarchitecture before RTL implementation.

---

## 1. Design Philosophy

### 1.1 Core Principles

1. **Bottom-up implementation**: Leaf modules first, integration last
2. **Clean hierarchy**: 3-level architecture (top → byte_ctrl → bit_ctrl)
3. **Single clock domain**: System clock throughout; SCL derived via prescaler
4. **Open-drain modeling**: Explicit `_oen` (output enable) and `_i` (input) signals

### 1.2 Design Inspiration

Architecture based on OpenCores I2C master controller (Richard Herveille) — a proven, silicon-validated design adapted for:
- Explicit arbitration detection with status flags
- Configurable clock stretching handling
- Modern verification with slave BFM

---

## 2. Module Hierarchy

```
i2c_controller_top
│
├── i2c_register_file        — Host-accessible registers
│   ├── PRERlo, PRERhi (16-bit prescaler)
│   ├── CTR (control register)
│   ├── TXR/RXR (transmit/receive data)
│   ├── CR/SR (command/status)
│   └── Interrupt generation
│
├── i2c_clock_gen            — SCL clock generation
│   ├── 16-bit prescaler counter
│   ├── 4x clock enable generation
│   └── Slave wait stall logic
│
└── i2c_byte_ctrl            — Byte-level transfer engine
    ├── 8-bit shift register
    ├── Bit counter (0-7 + ACK)
    ├── Byte-level FSM
    │
    └── i2c_bit_ctrl         — Bit-level bus operations
        ├── Bit-level FSM
        ├── SCL/SDA control
        │
        ├── i2c_bus_sync     — Metastability protection
        │   ├── Double-flop SDA synchronizer
        │   ├── Double-flop SCL synchronizer
        │   └── Edge detection
        │
        └── i2c_arb_detect   — Arbitration loss detection
            └── SDA comparison logic
```

---

## 3. Block Diagram

```
                          Host Interface
                    addr[2:0] wdata[7:0] rdata[7:0] wr_en rd_en
                         │         │         ▲        │     │
                         ▼         ▼         │        ▼     ▼
                ┌────────────────────────────────────────────────┐
                │              i2c_register_file                  │
                │  ┌─────────┐ ┌─────┐ ┌───────┐ ┌────────────┐  │
                │  │  PRER   │ │ CTR │ │TXR/RXR│ │   CR/SR    │  │
                │  │ 16-bit  │ │     │ │       │ │            │  │
                │  └────┬────┘ └──┬──┘ └───┬───┘ └─────┬──────┘  │
                └───────┼─────────┼────────┼───────────┼─────────┘
                        │         │        │           │        irq ──►
                        ▼         │        ▼           ▼
                ┌──────────────┐  │  ┌───────────────────────────────┐
                │ i2c_clock_gen│  │  │        i2c_byte_ctrl          │
                │              │  │  │                               │
                │  prescaler   │  │  │  ┌─────────────────────────┐  │
                │  counter     │  │  │  │     shift_register      │  │
                │              │  │  │  │        [7:0]            │  │
                │  ┌─────┐     │  │  │  └─────────────────────────┘  │
                │  │cnt0 │─────┼──┼──┼─►│  ┌─────────────────────┐   │
                │  │cnt1 │     │  │  │  │  │   i2c_bit_ctrl      │   │
                │  │cnt2 │     │  │  │  │  │                     │   │
                │  │cnt3 │     │  │  │  │  │  ┌───────────────┐  │   │
                │  └─────┘     │  │  │  │  │  │ i2c_bus_sync  │  │   │
                │              │  │  │  │  │  │               │  │   │
                │  slave_wait◄─┼──┼──┼──┼──┤  │ dSDA, dSCL   │  │   │
                │              │  │  │  │  │  │ sSDA_rise    │  │   │
                └──────────────┘  │  │  │  │  │ sSDA_fall    │  │   │
                                  │  │  │  │  │ sSCL_rise    │  │   │
                                  │  │  │  │  │ sSCL_fall    │  │   │
                                  │  │  │  │  └───────────────┘  │   │
                                  │  │  │  │  ┌───────────────┐  │   │
                                  │  │  │  │  │ i2c_arb_detect│  │   │
                                  │  │  │  │  │               │  │   │
                                  │  │  │  │  │ arb_lost ─────┼──┼──┼──► AL flag
                                  │  │  │  │  └───────────────┘  │   │
                                  │  │  │  └─────────────────────┘   │
                                  │  │  └────────────┬───────────────┘
                                  │  │               │
                                  │  │      scl_oen  sda_oen
                                  │  │      scl_i    sda_i
                                  │  │               │
                             ─────┴──┴───────────────┴──────
                                       I²C Bus
                                 (open-drain + pull-ups)
```

---

## 4. Data Flow

### 4.1 Write Transaction Flow

```
Host                      Register File              Byte Ctrl           Bit Ctrl           Bus
  │                            │                        │                   │                │
  │── write TXR ─────────────►│                        │                   │                │
  │── write CR (WR=1) ───────►│                        │                   │                │
  │                            │── cmd_start ─────────►│                   │                │
  │                            │                        │── START ─────────►│                │
  │                            │                        │                   │── S condition─►│
  │                            │                        │                   │◄── bus ────────│
  │                            │                        │── send byte ─────►│                │
  │                            │                        │                   │── 8 bits ─────►│
  │                            │                        │                   │── ACK ────────►│
  │                            │                        │                   │◄── ACK ────────│
  │                            │                        │◄── done ──────────│                │
  │                            │── SR.IF = 1 ──────────►│                   │                │
  │◄── irq ───────────────────│                        │                   │                │
  │── write CR (IACK) ───────►│                        │                   │                │
  │                            │── SR.IF = 0 ─────────►│                   │                │
```

### 4.2 Arbitration Loss Flow

```
Master A                Bit Ctrl           Bus          Master B
   │                       │                 │              │
   │── send bit '1' ──────►│                 │              │
   │                       │── drive SDA ───►│              │
   │                       │                 │◄── drive '0' │
   │                       │◄── SDA=0 ───────│              │
   │                       │── arb_lost ────►│              │
   │◄── AL flag ───────────│                 │              │
   │                       │── release bus ─►│              │
   │                       │                 │── cont. ────►│
```

---

## 5. Clock Generation

### 5.1 Prescaler Architecture

```
                    ┌─────────────────────────────────────┐
                    │          i2c_clock_gen              │
                    │                                     │
    clk ───────────►│  ┌───────────────────────────────┐  │
                    │  │   16-bit Prescaler Counter    │  │
    PRER[15:0] ────►│  │                               │  │
                    │  │   count = (count == PRER) ?   │  │
                    │  │            0 : count + 1      │  │
                    │  └───────────┬───────────────────┘  │
                    │              │ count == PRER        │
                    │              ▼                      │
                    │  ┌───────────────────────────────┐  │
                    │  │   2-bit Phase Counter         │  │
                    │  │                               │  │
                    │  │   phase = (phase + 1) & 2'b11 │  │
                    │  │   when tick                   │  │
                    │  └───────────┬───────────────────┘  │
                    │              │                      │
                    │              ▼  stall on slave_wait │
                    │  ┌───────────────────────────────┐  │
                    │  │   Clock Enable Generation     │  │
                    │  │                               │  │
                    │  │   cnt0 = (phase == 0) & tick  │  │
                    │  │   cnt1 = (phase == 1) & tick  │  │
                    │  │   cnt2 = (phase == 2) & tick  │  │
                    │  │   cnt3 = (phase == 3) & tick  │  │
                    │  └───────────────────────────────┘  │
                    │                                     │
    slave_wait ◄────┤◄── from bit_ctrl (clock stretch)   │
                    │                                     │
                    └─────────────────────────────────────┘
```

### 5.2 4-Phase Clock Enable

```
Phase   cnt0    cnt1    cnt2    cnt3    SCL     Action
─────   ────    ────    ────    ────    ────    ──────
  0       1       0       0       0     LOW     Drive/sample SDA
  1       0       1       0       0     RISE    SCL LOW→HIGH
  2       0       0       1       0     HIGH    Check arbitration, sample data
  3       0       0       0       1     FALL    SCL HIGH→LOW

SCL = ~(cnt1 | cnt2)  (when not stretched)
```

### 5.3 Clock Stretching Stalling

```
                    Normal Operation:
clk:    _|‾|_|‾|_|‾|_|‾|_|‾|_|‾|_|‾|_|‾|_|‾|_|‾|_|‾|_
tick:   ___|‾‾‾‾‾‾‾|_____|‾‾‾‾‾‾‾|_____|‾‾‾‾‾‾‾|_____
cnt0:   _________|‾‾‾‾‾‾‾‾‾‾‾|_______________________
cnt1:   _____________________|‾‾‾‾‾‾‾‾‾‾‾|___________
cnt2:   _______________________________|‾‾‾‾‾‾‾‾‾‾‾|_
cnt3:   ___________________________________________|...

                    With Clock Stretching:
clk:    _|‾|_|‾|_|‾|_|‾|_|‾|_|‾|_|‾|_|‾|_|‾|_|‾|_|‾|_
tick:   ___|‾‾‾‾‾‾‾|_____|‾‾‾‾‾‾‾|___________________
slave:  __________________________|‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾|_
cnt0:   _________|‾‾‾‾‾‾‾‾‾‾‾|_______________________
cnt1:   _____________________|‾‾‾‾ (stalled) ‾‾‾‾‾‾‾|_
                                 ↑
                         prescaler stalls while slave_wait=1
```

---

## 6. Reset Strategy

### 6.1 Reset Sources

| Source | Type | Effect |
|--------|------|--------|
| `rst_n` | Synchronous, active-low | All registers to reset state, FSMs to IDLE |
| `EN=0` (CTR register) | Soft reset | Core disabled, outputs tri-stated |
| Arbitration loss | Internal | FSMs to IDLE, bus released |

### 6.2 Reset Values

| Module | Key Reset Values |
|--------|------------------|
| `i2c_register_file` | PRER=0xFFFF, CTR=0x00, SR=0x00 |
| `i2c_clock_gen` | prescaler=0, phase=0 |
| `i2c_byte_ctrl` | FSM=IDLE, shift_reg=0, bit_cnt=0 |
| `i2c_bit_ctrl` | FSM=IDLE, scl_oen=1, sda_oen=1 |
| `i2c_bus_sync` | All sync registers=1 (bus idle) |

---

## 7. Interrupt System

### 7.1 Interrupt Sources

| Source | Flag | Set Condition | Clear Condition |
|--------|------|---------------|-----------------|
| Transfer complete | IF | Byte transfer done | Write IACK to CR |
| Arbitration lost | AL + IF | Arbitration loss detected | Write IACK to CR |

### 7.2 Interrupt Generation

```verilog
// In i2c_register_file
wire int_pending = sr_if | sr_al;
wire irq_output = int_pending & ctr_ien;

// IRQ asserts when:
// - IF flag is set (transfer complete or arbitration lost)
// - AND IEN bit in CTR is set
```

---

## 8. Area and Timing Targets

### 8.1 Area Estimates

| Module | FF Count | LUT Count (FPGA) | Gate Count (ASIC) |
|--------|----------|------------------|-------------------|
| `i2c_bus_sync` | 6 | 10 | 50 |
| `i2c_arb_detect` | 0 | 5 | 20 |
| `i2c_clock_gen` | 18 | 15 | 200 |
| `i2c_bit_ctrl` | 15 | 80 | 800 |
| `i2c_byte_ctrl` | 12 | 50 | 500 |
| `i2c_register_file` | 32 | 60 | 600 |
| **Total** | **83** | **220** | **~2200** |

### 8.2 Timing

- Target system clock: 50 MHz (20 ns period)
- Critical path: register_file read → byte_ctrl → bit_ctrl → arb_detect
- Timing margin: expect < 15 ns critical path

---

## 9. Design Verification Hooks

### 9.1 Internal Signals for Debug

```verilog
// Debug signals exposed for verification
output [3:0]  dbg_bit_ctrl_state;
output [2:0]  dbg_byte_ctrl_state;
output [3:0]  dbg_bit_cnt;
output        dbg_scl_sync;
output        dbg_sda_sync;
output        dbg_arb_lost;
output        dbg_slave_wait;
```

### 9.2 FSM State Encoding

State encodings chosen for one-hot implementation:
- Easy coverage analysis
- Fast state transitions
- Clear debug visibility

---

**Document Version**: 1.0  
**Created**: 2026-03-15  
**Author**: SilicogenAI