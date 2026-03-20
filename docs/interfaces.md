# I²C Controller Interfaces

**Document Purpose**: Define all external interfaces and register map.

---

## 1. Top-Level Ports

### 1.1 Port Table

| Port | Width | Direction | Description |
|------|-------|-----------|-------------|
| `clk` | 1 | Input | System clock (50 MHz typical) |
| `rst_n` | 1 | Input | Active-low synchronous reset |
| `addr` | 3 | Input | Register address select |
| `wdata` | 8 | Input | Write data from host |
| `rdata` | 8 | Output | Read data to host |
| `wr_en` | 1 | Input | Write enable strobe |
| `rd_en` | 1 | Input | Read enable strobe |
| `irq` | 1 | Output | Interrupt request (active HIGH) |
| `scl_i` | 1 | Input | SCL bus input (from bus) |
| `scl_o` | 1 | Output | SCL bus output (always 0) |
| `scl_oen` | 1 | Output | SCL output enable (1=release, 0=drive LOW) |
| `sda_i` | 1 | Input | SDA bus input (from bus) |
| `sda_o` | 1 | Output | SDA bus output (always 0) |
| `sda_oen` | 1 | Output | SDA output enable (1=release, 0=drive LOW) |

### 1.2 Port Timing

```
Register Write:
                ┌─────────┐
clk      ───────┘         └──────
                ┌─────────┐
wr_en    ───────┘         └──────
                ┌─────────┐
addr[2:0]───────┘  0x02   └──────
                ┌─────────┐
wdata[7:0]──────┘  0x55   └──────

Register Read:
                ┌─────────┐
clk      ───────┘         └──────
                ┌─────────┐
rd_en    ───────┘         └──────
                ┌─────────┐
addr[2:0]───────┘  0x04   └──────
                      ┌───┐
rdata[7:0]────────────┤0x00├─────
                      └───┘
                       ↑
               Data valid next cycle
```

---

## 2. Register Map

### 2.1 Register Summary

| Offset | Name | Access | Reset | Description |
|--------|------|--------|-------|-------------|
| 0x00 | PRERlo | R/W | 0xFF | Clock prescaler low byte |
| 0x01 | PRERhi | R/W | 0xFF | Clock prescaler high byte |
| 0x02 | CTR | R/W | 0x00 | Control register |
| 0x03 | TXR | W | 0x00 | Transmit register |
| 0x03 | RXR | R | 0x00 | Receive register |
| 0x04 | CR | W | 0x00 | Command register |
| 0x04 | SR | R | 0x00 | Status register |

### 2.2 Register Bit Definitions

#### PRERlo (0x00) — Prescaler Low Byte

| Bit | Name | Access | Reset | Description |
|-----|------|--------|-------|-------------|
| 7:0 | prescale[7:0] | R/W | 0xFF | Low byte of 16-bit prescaler |

#### PRERhi (0x01) — Prescaler High Byte

| Bit | Name | Access | Reset | Description |
|-----|------|--------|-------|-------------|
| 7:0 | prescale[15:8] | R/W | 0xFF | High byte of 16-bit prescaler |

**Prescaler Formula**:
```
fSCL = fSYS / (5 × (PRERhi:PRERlo + 1))

Example: fSYS = 50 MHz
  PRER = 0x0063 (99)  → fSCL = 100 kHz  (Standard mode)
  PRER = 0x0018 (24)  → fSCL = 400 kHz  (Fast mode)
  PRER = 0x0009 (9)   → fSCL = 1 MHz    (Fast+ mode)
```

#### CTR (0x02) — Control Register

| Bit | Name | Access | Reset | Description |
|-----|------|--------|-------|-------------|
| 7 | EN | R/W | 0 | Core enable (0=disabled, 1=enabled) |
| 6 | IEN | R/W | 0 | Interrupt enable (0=disabled, 1=enabled) |
| 5:0 | — | R | 0 | Reserved, read as 0 |

**CTR.EN Behavior**:
- EN = 0: Core disabled, FSMs held in IDLE, SCL/SDA tri-stated
- EN = 1: Normal operation
- Transition 0→1: No effect on registers, FSMs start from IDLE
- Transition 1→0: FSMs reset, bus released

**CTR.IEN Behavior**:
- IEN = 0: `irq` output always LOW
- IEN = 1: `irq` reflects `SR.IF` flag status

#### TXR (0x03) — Transmit Register (Write Only)

| Bit | Name | Access | Reset | Description |
|-----|------|--------|-------|-------------|
| 7:0 | data[7:0] | W | 0x00 | Byte to transmit |

**Usage**:
- For address phase: `{slave_addr[6:0], R/W}`
- For data phase: `data_byte[7:0]`
- Must be written before setting CR.WR or CR.RD

#### RXR (0x03) — Receive Register (Read Only)

| Bit | Name | Access | Reset | Description |
|-----|------|--------|-------|-------------|
| 7:0 | data[7:0] | R | 0x00 | Last received byte |

**Behavior**:
- Updated after each read transfer completes
- Contains last byte received from slave

#### CR (0x04) — Command Register (Write Only)

| Bit | Name | Access | Reset | Description |
|-----|------|--------|-------|-------------|
| 7 | STA | W | 0 | Generate START condition |
| 6 | STO | W | 0 | Generate STOP condition |
| 5 | RD | W | 0 | Read from slave |
| 4 | WR | W | 0 | Write to slave |
| 3 | ACK | W | 0 | ACK/NACK control (0=ACK, 1=NACK) |
| 2:1 | — | — | 0 | Reserved |
| 0 | IACK | W | 0 | Interrupt acknowledge |

**Command Bit Combinations**:

| STA | STO | RD | WR | Action |
|-----|-----|----|----|--------|
| 1 | 0 | 0 | 1 | START + write address/data |
| 0 | 1 | 0 | 0 | STOP |
| 1 | 1 | 0 | 1 | START + write + STOP (single byte) |
| 0 | 0 | 1 | 0 | Read byte from slave |
| 1 | 0 | 1 | 0 | Repeated START + read |
| 0 | 1 | 1 | 0 | Read + STOP |

**ACK Bit Meaning**:
- During read operation: ACK=0 sends ACK after byte, ACK=1 sends NACK
- Use NACK on last byte of read transaction

**IACK Behavior**:
- Writing IACK=1 clears SR.IF and SR.AL flags
- IACK is self-clearing (no state held)

#### SR (0x04) — Status Register (Read Only)

| Bit | Name | Access | Reset | Description |
|-----|------|--------|-------|-------------|
| 7 | RxACK | R | 0 | Received ACK (0=ACK, 1=NACK) |
| 6 | BUSY | R | 0 | Bus busy (START detected, no STOP yet) |
| 5 | AL | R | 0 | Arbitration lost |
| 4:2 | — | R | 0 | Reserved, read as 0 |
| 1 | TIP | R | 0 | Transfer in progress |
| 0 | IF | R | 0 | Interrupt flag |

**Status Bit Behavior**:

| Bit | Set Condition | Clear Condition |
|-----|---------------|-----------------|
| RxACK | After each byte transfer (reflects slave response) | Updated on next transfer |
| BUSY | START detected on bus | STOP detected on bus |
| AL | Arbitration loss detected | Write IACK to CR |
| TIP | Command issued (STA/STO/RD/WR) | Transfer complete |
| IF | Transfer complete or arbitration lost | Write IACK to CR |

---

## 3. Operation Sequences

### 3.1 Single Byte Write

```
1. Write PRERlo, PRERhi  — Set clock frequency
2. Write CTR = 0x80      — Enable core (EN=1)
3. Write TXR = {addr, 0} — Slave address + write bit
4. Write CR = 0x90       — STA=1, WR=1 (START + write address)
5. Poll SR.IF or wait for IRQ
6. Read SR, check RxACK  — Verify slave responded
7. Write TXR = data      — Data byte to send
8. Write CR = 0x10       — WR=1 (write data)
9. Poll SR.IF or wait for IRQ
10. Write CR = 0x40      — STO=1 (STOP)
11. Poll SR.IF or wait for IRQ
```

### 3.2 Single Byte Read

```
1. Write PRERlo, PRERhi  — Set clock frequency
2. Write CTR = 0x80      — Enable core (EN=1)
3. Write TXR = {addr, 1} — Slave address + read bit
4. Write CR = 0x90       — STA=1, WR=1 (START + write address)
5. Poll SR.IF or wait for IRQ
6. Read SR, check RxACK  — Verify slave responded
7. Write CR = 0x28       — RD=1, ACK=1 (read + NACK for last byte)
8. Poll SR.IF or wait for IRQ
9. Read RXR              — Get received data
10. Write CR = 0x40      — STO=1 (STOP)
11. Poll SR.IF or wait for IRQ
```

### 3.3 Multi-Byte Read (N bytes)

```
1. Setup PRER, CTR as above
2. Send address with R/W=1
3. For bytes 1 to N-1:
   a. Write CR = 0x20    — RD=1, ACK=0 (read + ACK)
   b. Poll SR.IF
   c. Read RXR
4. For last byte:
   a. Write CR = 0x28    — RD=1, ACK=1 (read + NACK)
   b. Poll SR.IF
   c. Read RXR
5. Write CR = 0x40       — STO=1 (STOP)
```

### 3.4 Combined Write-Read (Register Read)

```
1. Setup PRER, CTR as above
2. Write TXR = {addr, 0} — Write mode
3. Write CR = 0x90       — START + write
4. Poll SR.IF
5. Write TXR = reg_addr  — Register to read
6. Write CR = 0x10       — Write
7. Poll SR.IF
8. Write TXR = {addr, 1} — Read mode
9. Write CR = 0x90       — Repeated START + write
10. Poll SR.IF
11. Write CR = 0x28      — Read + NACK
12. Poll SR.IF
13. Read RXR
14. Write CR = 0x40      — STOP
```

---

## 4. Timing Diagrams

### 4.1 Write Transaction

```
               ┌─────────────────────────────────────────┐
               │            I²C Bus Signals               │
               └─────────────────────────────────────────┘

SCL:  ‾‾‾\_____________________/‾‾\___/‾‾\___/‾‾\___/‾‾\___ ... ___/‾‾\_______/‾‾‾
          │<tHD:STA>│<tLOW>│ tHIGH │                              │<tSU:STO>│
SDA:  ‾‾‾\_____________________/‾‾\___/‾‾\___/‾‾\___/‾‾\___ ... ___________/‾‾‾
          │ START  │ A6  │ A5  │ A4  │ ... │ A0 │W│ACK│ D7 ... D0 │ACK│ STOP │
          │        │<---- Address byte ---->│   │   │<- Data ->│   │      │
                                    ↑                           ↑
                              Slave ACK                     Slave ACK

Host Interface:
      ┌────────┐        ┌────────┐        ┌────────┐        ┌────────┐
TXR:  │  addr  │        │  data  │        │        │        │        │
      └────────┘        └────────┘        └────────┘        └────────┘
                     ┌────────┐        ┌────────┐        ┌────────┐
CR:                  │ STA+WR │        │   WR   │        │  STO   │
                     └────────┘        └────────┘        └────────┘
                                                            ┌────┐
SR.IF:                                                     │ IF │
                                                            └────┘
```

### 4.2 Read Transaction

```
SCL:  ‾‾‾\_____________________/‾‾\___/‾‾\___ ... ___/‾‾\_______/‾‾‾
SDA:  ‾‾‾\_____________________/‾‾\___/‾‾\___ ... ___________/‾‾‾
          │ START  │<-- Address + R -->│ACK│<- Data ->│NACK│ STOP │
                                    ↑           ↑
                              Slave ACK    Master NACK (last byte)

Host Interface:
      ┌────────┐        ┌────────┐        ┌────────┐
TXR:  │addr+R │        │        │        │        │
      └────────┘        └────────┘        └────────┘
                     ┌────────┐        ┌────────┐
CR:                  │ STA+WR │        │RD+NACK│        │  STO   │
                     └────────┘        └────────┘        └────────┘
                                            ┌────┐
RXR:                                        │data│
                                            └────┘
```

### 4.3 Arbitration Loss

```
Master A:
  SCL: ‾‾‾\___/‾‾\___/‾‾\___/‾‾\___/‾‾\___/‾‾\___
  SDA: ‾‾‾\___/‾‾\___/‾‾\___/‾‾\_____________ (releases after loss)
                 drives 1, reads 0 → LOSES

Master B:
  SCL: ‾‾‾\___/‾‾\___/‾‾\___/‾‾\___/‾‾\___/‾‾\___
  SDA: ‾‾‾\___/‾‾\___/‾‾\___/‾‾\___/‾‾\___/‾‾\___ (continues)
                 drives 0, reads 0 → WINS

Bus (wired-AND):
  SCL: ‾‾‾\___/‾‾\___/‾‾\___/‾‾\___/‾‾\___/‾‾\___
  SDA: ‾‾‾\___/‾‾\___/‾‾\___/‾‾\___/‾‾\___/‾‾\___

Master A Status:
                    ┌────┐
SR.AL:              │ AL │ (set when loss detected)
                    └────┘
```

### 4.4 Clock Stretching

```
Master SCL output:   ___/‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾\____
                     (master releases, expecting HIGH)

Slave stretching:        ____________________
Bus SCL:            ___/                    \____
                         ↑ slave holds LOW

Master detects:    slave_wait = (scl_oen=1) & (scl_i=0)

Effect:
  - Clock prescaler stalls
  - SCL HIGH period extends
  - Master waits until scl_i=1
  - Normal operation resumes
```

---

## 5. I/O Cell Integration

### 5.1 FPGA Integration

```verilog
// In FPGA top-level
IOBUF scl_iobuf (
    .IO  (SCL_PAD),     // External pin
    .I   (1'b0),        // Always drive 0 (open-drain)
    .O   (scl_i),       // Input from pad
    .T   (scl_oen)      // Tri-state control (1=Z, 0=drive)
);

IOBUF sda_iobuf (
    .IO  (SDA_PAD),
    .I   (1'b0),
    .O   (sda_i),
    .T   (sda_oen)
);
```

### 5.2 ASIC Integration

```
External Pad
     │
     │  scl_i
     ├───►│─────────────────────┐
     │    │  Input              │
     │    │  Buffer             ├───► to i2c_controller_top.scl_i
     │    │                     │
     │    │  Output             │
     │    │  Buffer    ◄────────┤◄── from i2c_controller_top.scl_o (tied to 0)
     │    │                     │
     │    │  Tri-state  ◄───────┤◄── from i2c_controller_top.scl_oen
     │    │  Control            │
     │    └─────────────────────┘
     │
    ─┴─  Pull-up resistor (external)
```

---

**Document Version**: 1.0  
**Created**: 2026-03-15  
**Author**: SilicogenAI