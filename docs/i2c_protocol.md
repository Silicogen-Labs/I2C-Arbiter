# I²C Protocol Reference

**Reference**: NXP UM10204 "I²C-bus specification and user manual" Rev. 7.0

---

## 1. Bus Fundamentals

### 1.1 Physical Layer

- **Two-wire serial bus**: SDA (Serial Data) and SCL (Serial Clock)
- **Open-drain drivers**: Devices can only pull lines LOW; lines are HIGH via external pull-up resistors
- **Wired-AND behavior**: Multiple devices can drive the bus simultaneously; bus is LOW if any device pulls it LOW
- **Voltage levels**: Standard-mode/Fast-mode (3.3V or 5V), Fast-mode Plus (3.3V typical)

### 1.2 Open-Drain Modeling

```
         VCC
          |
        [R_p] (pull-up resistor, typically 4.7kΩ)
          |
    ------+------ SDA/SCL bus line
          |
     +----+----+
     |  Device |
     |  Driver |---- to GND when active
     +---------+

Signal Convention in RTL:
  _o   = Output (always 0, open-drain can only pull LOW)
  _i   = Input (bus state after pull-up)
  _oen = Output Enable (active LOW: 0=driving, 1=released/tri-state)
```

---

## 2. Signal Conditions

### 2.1 START Condition (S)

```
SCL:  ‾‾‾‾‾‾‾‾\____________
SDA:  ‾‾‾\_________________
           ↑
       START: SDA HIGH→LOW while SCL is HIGH
```

**Timing Requirements**:
| Mode | tHD:STA (hold) | tSU:STA (setup) |
|------|----------------|-----------------|
| Standard (100kHz) | 4.0 µs | 4.7 µs |
| Fast (400kHz) | 0.6 µs | 0.6 µs |
| Fast+ (1MHz) | 0.26 µs | 0.26 µs |

### 2.2 STOP Condition (P)

```
SCL:  ________/‾‾‾‾‾‾‾‾
SDA:  ________/‾‾‾‾‾‾‾‾
              ↑
      STOP: SDA LOW→HIGH while SCL is HIGH
```

**Timing Requirements**:
| Mode | tSU:STO (setup) |
|------|-----------------|
| Standard (100kHz) | 4.0 µs |
| Fast (400kHz) | 0.6 µs |
| Fast+ (1MHz) | 0.26 µs |

### 2.3 Repeated START (Sr)

- A START condition without a preceding STOP
- Used for direction change (write→read) without releasing bus
- Same timing as START condition

### 2.4 Data Validity

```
SCL:  ____/‾‾‾‾‾‾\____
SDA:  ----<stable>----
           ↑
     SDA must be stable while SCL is HIGH
     SDA may change only when SCL is LOW
```

**Timing Requirements**:
| Mode | tSU:DAT (setup) | tHD:DAT (hold) |
|------|-----------------|----------------|
| Standard (100kHz) | 250 ns | 0 ns (min) |
| Fast (400kHz) | 100 ns | 0 ns (min) |
| Fast+ (1MHz) | 50 ns | 0 ns (min) |

---

## 3. Data Transfer

### 3.1 Byte Format

```
         MSB                                    LSB    ACK/NACK
         ↓                                      ↓      ↓
    ____/‾‾\____/‾‾\____/‾‾\____/‾‾\____/‾‾\____/‾‾\____/‾‾\____
SCL: | 7 | 6 | 5 | 4 | 3 | 2 | 1 | 0 | ACK |
SDA: |D7 |D6 |D5 |D4 |D3 |D2 |D1 |D0 | A |
    ‾‾‾‾    ‾‾‾‾    ‾‾‾‾    ‾‾‾‾    ‾‾‾‾    ‾‾‾‾    ‾‾‾‾    ‾‾‾‾

- 8 data bits transmitted, MSB first
- 9th clock: receiver acknowledges (ACK=LOW) or not (NACK=HIGH)
- Master generates all clock pulses
```

### 3.2 ACK/NACK

| Condition | SDA Level | Meaning |
|-----------|-----------|---------|
| ACK | LOW (0) | Receiver acknowledges; more data expected |
| NACK | HIGH (1) | Receiver not responding or transfer complete |

**ACK Generation**:
- After address byte: addressed slave pulls SDA LOW
- After data byte (write): slave acknowledges receipt
- After data byte (read): master acknowledges (more data) or NACKs (last byte)

---

## 4. Addressing

### 4.1 7-Bit Addressing

```
     START                          ACK
       ↓                             ↓
       |  A6  A5  A4  A3  A2  A1  A0 | R/W |
    ___|___|___|___|___|___|___|___|_____|____
SCL | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 |  9  |
    ‾‾‾|‾‾‾|‾‾‾|‾‾‾|‾‾‾|‾‾‾|‾‾‾|‾‾‾|‾‾‾‾‾|‾‾‾‾
SDA |<----- 7-bit address ------->| R/W | ACK |

Address byte = {addr[6:0], R/W}
R/W = 0 → Write (master → slave)
R/W = 1 → Read (slave → master)
```

**Reserved Addresses**:
| Address | Purpose |
|---------|---------|
| 0x00 | General call |
| 0x01 | CBUS address (not I²C) |
| 0x02-0x07 | Reserved |
| 0x78-0x7B | 10-bit addressing preamble |
| 0x7C-0x7F | Reserved |

### 4.2 10-Bit Addressing

```
     START                                           ACK    ACK
       ↓                                              ↓      ↓
       | 1   1   1   1   0  A9  A8 | R/W | A7  A6  A5  A4  A3  A2  A1  A0 |
    ___|___|___|___|___|___|___|___|_____|___|___|___|___|___|___|___|___|
SCL | 1 | 2 | 3 | 4 | 5 | 6 | 7 |  8  | 9 | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 |
    ‾‾‾|‾‾‾|‾‾‾|‾‾‾|‾‾‾|‾‾‾|‾‾‾|‾‾‾‾‾|‾‾‾|‾‾‾|‾‾‾|‾‾‾|‾‾‾|‾‾‾|‾‾‾|‾‾‾|‾‾‾|
SDA |<-- 11110 prefix --><-high->|R/W|<---- lower 8 address bits ---->|

First byte:  11110 A9 A8 R/W (prefix + upper 2 bits + direction)
Second byte: A7 A6 A5 A4 A3 A2 A1 A0 (lower 8 bits)
```

---

## 5. Transaction Examples

### 5.1 Master Write (7-bit)

```
  S | Addr+W | ACK | Data1 | ACK | Data2 | ACK | ... | P
    |<- 1 ->|     |<- 2 ->|     |<- 3 ->|     |     |
    
1. Master sends address with R/W=0
2. Slave acknowledges
3. Master sends data bytes, slave ACKs each
4. Master sends STOP
```

### 5.2 Master Read (7-bit)

```
  S | Addr+R | ACK | Data1 | ACK | Data2 | NACK | P
    |<- 1 ->|     |<- 2 ->|     |<- 3 ->|      |
    
1. Master sends address with R/W=1
2. Slave acknowledges
3. Slave sends data bytes
4. Master ACKs for more, NACKs for last byte
5. Master sends STOP
```

### 5.3 Combined (Write then Read)

```
  S | Addr+W | ACK | RegAddr | ACK | Sr | Addr+R | ACK | Data | NACK | P
    |        |     |         |     |    |        |     |      |      |
    
1. Master writes register address
2. Repeated START (Sr) changes direction
3. Master reads data from register
```

---

## 6. Multi-Master Operation

### 6.1 Clock Synchronization

- Multiple masters can generate clocks simultaneously
- SCL LOW period = longest LOW of all masters (wired-AND)
- SCL HIGH period = shortest HIGH of all masters

```
Master 1 SCL: ‾‾‾\___________/‾‾‾‾‾‾‾‾\____
Master 2 SCL: ‾‾‾\__________________/‾‾‾‾\____
Bus SCL:      ‾‾‾\__________________/‾‾‾‾\____
                        ↑
              Bus SCL = wired-AND of all master SCLs
```

### 6.2 Arbitration

- Occurs during SCL HIGH when multiple masters transmit simultaneously
- Each master compares SDA output vs SDA input
- Master loses arbitration when it drives HIGH but reads LOW
- Losing master must immediately release SDA (switch to slave mode or retry)

```
Master A: 1 0 1 1 ... (drives SDA)
Master B: 1 0 0 1 ... (drives SDA)
Bus SDA:  1 0 0 1 ... (wired-AND)
                ↑
          Master A loses: drove 1, read 0
```

---

## 7. Clock Stretching

### 7.1 Mechanism

- Slave can hold SCL LOW to pause master
- Master must detect and wait (no timeout in I²C spec)
- Common in slow devices (EEPROMs, sensors)

```
Master releases SCL (scl_oen=1):  ____/‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾\____
Slave holds SCL LOW:                  _______________
Actual SCL on bus:                ___/               \____
                                       ↑
                            Slave stretching clock
```

### 7.2 Detection

```verilog
slave_wait = scl_oen & ~scl_i;
// scl_oen = 1: master released SCL (expecting HIGH)
// scl_i = 0: but SCL is still LOW (slave holding)
```

---

## 8. Timing Parameters Summary

| Parameter | Symbol | Standard | Fast | Fast+ | Unit |
|-----------|--------|----------|------|-------|------|
| SCL frequency | fSCL | 0-100 | 0-400 | 0-1000 | kHz |
| Hold time START | tHD:STA | 4.0 | 0.6 | 0.26 | µs |
| Setup time START | tSU:STA | 4.7 | 0.6 | 0.26 | µs |
| SCL LOW period | tLOW | 4.7 | 1.3 | 0.5 | µs |
| SCL HIGH period | tHIGH | 4.0 | 0.6 | 0.26 | µs |
| Data setup time | tSU:DAT | 250 | 100 | 50 | ns |
| Data hold time | tHD:DAT | 0 | 0 | 0 | ns |
| Bus free time | tBUF | 4.7 | 1.3 | 0.5 | µs |
| Rise time | tR | 1000 | 300 | 120 | ns |
| Fall time | tF | 300 | 300 | 120 | ns |

---

## 9. Implementation Notes

### 9.1 Prescaler Calculation

For a system clock `fSYS` and desired SCL frequency `fSCL`:

```
PRER = (fSYS / (5 × fSCL)) - 1

The factor of 5 accounts for 4-phase clock enable scheme:
- cnt0: SCL LOW midpoint (drive/sample SDA)
- cnt1: SCL LOW→HIGH transition
- cnt2: SCL HIGH midpoint (arbitration check)
- cnt3: SCL HIGH→LOW transition

Example: fSYS = 50 MHz, fSCL = 100 kHz
PRER = (50,000,000 / (5 × 100,000)) - 1 = 99 (0x63)
```

### 9.2 Minimum System Clock

For reliable operation:
```
fSYS,min = 5 × fSCL,max × 2
         = 5 × 1 MHz × 2 = 10 MHz

Recommended: fSYS ≥ 50 MHz for Fast+ mode with margin
```

---

**Document Version**: 1.0  
**Created**: 2026-03-15  
**Author**: SilicogenAI