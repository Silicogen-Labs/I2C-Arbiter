# I²C Controller State Machines

**Document Purpose**: Define all FSM states, transitions, and control signals.

---

## 1. Bit Controller FSM (i2c_bit_ctrl)

### 1.1 State Encoding

```verilog
// 5-bit state encoding to accommodate all 18 states
localparam [4:0]
    IDLE    = 5'b00000,
    START_A = 5'b00001,
    START_B = 5'b00010,
    START_C = 5'b00011,
    START_D = 5'b00100,
    START_E = 5'b00101,
    STOP_A  = 5'b00110,
    STOP_B  = 5'b00111,
    STOP_C  = 5'b01000,
    STOP_D  = 5'b01001,
    RD_A    = 5'b01010,
    RD_B    = 5'b01011,
    RD_C    = 5'b01100,
    RD_D    = 5'b01101,
    WR_A    = 5'b01110,
    WR_B    = 5'b01111,
    WR_C    = 5'b10000,
    WR_D    = 5'b10001;
```

### 1.2 State Transition Diagram

```
                                    ┌─────────┐
                              ┌────►│  IDLE   │◄────┐
                              │     └─────────┘     │
                              │         │          │
                         STOP_D       START      STOP_A
                              │         │          │
                              │         ▼          │
                              │     ┌─────────┐    │
                              │     │ START_A │    │
                              │     └────┬────┘    │
                              │          │ cnt1    │
                              │          ▼         │
                              │     ┌─────────┐    │
                              │     │ START_B │    │
                              │     └────┬────┘    │
                              │          │ cnt2    │
                              │          ▼         │
                              │     ┌─────────┐    │
                              │     │ START_C │    │
                              │     └────┬────┘    │
                              │          │ cnt3    │
                              │          ▼         │
                              │     ┌─────────┐    │
                              │     │ START_D │    │
                              │     └────┬────┘    │
                              │          │ cnt0    │
                              │          ▼         │
                              │     ┌─────────┐    │
                              │     │ START_E │────┘ (done)
                              │     └─────────┘
                              │
    ┌─────────┐    cnt0    ┌──┴──┐    cnt1    ┌─────────┐
    │ STOP_A  │◄───────────┤IDLE │───────────►│ STOP_B  │
    └────┬────┘            └─────┘            └────┬────┘
         │ cnt1                                  │ cnt2
         ▼                                       ▼
    ┌─────────┐                            ┌─────────┐
    │ STOP_C  │                            │ STOP_D  │──► IDLE
    └─────────┘                            └─────────┘


    WRITE PATH:                              READ PATH:
    
    ┌─────────┐                             ┌─────────┐
    │  WR_A   │◄── IDLE (write cmd)         │  RD_A   │◄── IDLE (read cmd)
    └────┬────┘                             └────┬────┘
         │ cnt0 (drive SDA)                      │ cnt0
         ▼                                       ▼
    ┌─────────┐                             ┌─────────┐
    │  WR_B   │                             │  RD_B   │
    └────┬────┘                             └────┬────┘
         │ cnt1 (SCL rise)                      │ cnt1 (SCL rise)
         ▼                                       ▼
    ┌─────────┐                             ┌─────────┐
    │  WR_C   │◄── check arb here            │  RD_C   │◄── sample SDA here
    └────┬────┘                             └────┬────┘
         │ cnt2 (SCL high)                      │ cnt2 (SCL high)
         ▼                                       ▼
    ┌─────────┐                             ┌─────────┐
    │  WR_D   │                             │  RD_D   │──► done
    └─────────┘                             └─────────┘
         │ cnt3 (SCL fall)
         ▼
       done
```

### 1.3 State Actions

| State | SCL | SDA | Action | Next State |
|-------|-----|-----|--------|------------|
| IDLE | Z (oen=1) | Z (oen=1) | Wait for command | START_A / STOP_A / WR_A / RD_A |
| START_A | Z | Z | Hold both HIGH | START_B (on cnt1) |
| START_B | Z | 0 (drive) | SDA HIGH→LOW (START) | START_C (on cnt2) |
| START_C | 0 (drive) | 0 | SCL HIGH→LOW | START_D (on cnt3) |
| START_D | 0 | 0 | Hold SCL LOW | START_E (on cnt0) |
| START_E | 0 | 0 | Release SDA | IDLE (done signal) |
| STOP_A | 0 | 0 | SCL LOW, SDA LOW | STOP_B (on cnt1) |
| STOP_B | Z | 0 | SCL HIGH, SDA still LOW | STOP_C (on cnt2) |
| STOP_C | Z | Z | SDA LOW→HIGH (STOP) | STOP_D (on cnt3) |
| STOP_D | Z | Z | Hold for tBUF | IDLE (done signal) |
| WR_A | 0 | data bit | Drive SDA while SCL LOW | WR_B (on cnt1) |
| WR_B | Z | data bit | SCL rising edge | WR_C (on cnt2) |
| WR_C | Z | Z | Check arbitration | WR_D (on cnt3) or IDLE (arb lost) |
| WR_D | 0 | Z | SCL falling edge | IDLE (done signal) |
| RD_A | 0 | Z | Release SDA | RD_B (on cnt1) |
| RD_B | Z | Z | SCL rising edge | RD_C (on cnt2) |
| RD_C | Z | Z | Sample SDA (read bit) | RD_D (on cnt3) |
| RD_D | 0 | ack/nack | Drive ACK/NACK | IDLE (done signal) |

### 1.4 Output Control Signals

```verilog
// SCL control
always @(*) begin
    case (state)
        START_C, START_D, START_E, STOP_A,
        WR_A, WR_D, RD_A, RD_D:
            scl_oen = 1'b0;  // Drive SCL LOW
        default:
            scl_oen = 1'b1;  // Release SCL (HIGH via pull-up)
    endcase
end

// SDA control
always @(*) begin
    case (state)
        START_B, START_C, START_D:
            sda_oen = 1'b0;  // Drive SDA LOW (START condition)
        STOP_A, STOP_B:
            sda_oen = 1'b0;  // Drive SDA LOW (before STOP)
        WR_A, WR_B:
            sda_oen = ~din;  // Drive data bit (0=drive LOW, 1=release)
        RD_D:
            sda_oen = ~ack_out;  // Drive ACK/NACK
        default:
            sda_oen = 1'b1;  // Release SDA
    endcase
end
```

---

## 2. Byte Controller FSM (i2c_byte_ctrl)

### 2.1 State Encoding

```verilog
localparam [2:0]
    BYTE_IDLE   = 3'b000,
    BYTE_START  = 3'b001,
    BYTE_READ   = 3'b010,
    BYTE_WRITE  = 3'b011,
    BYTE_ACK    = 3'b100;
```

### 2.2 State Transition Diagram

```
                    ┌───────────┐
                    │ BYTE_IDLE │◄─────────────────────┐
                    └─────┬─────┘                      │
                          │ cmd_start                  │
                          ▼                            │
                    ┌───────────┐                      │
                    │BYTE_START │──────────────────────┤
                    └─────┬─────┘ (done, goto ACK)     │
                          │ start_done                 │
                          ▼                            │
         ┌────────────────┼────────────────┐           │
         │ cmd_write      │ cmd_read       │           │
         ▼                ▼                │           │
    ┌───────────┐   ┌───────────┐          │           │
    │BYTE_WRITE │   │ BYTE_READ │          │           │
    └─────┬─────┘   └─────┬─────┘          │           │
          │ bit_done(8)   │ bit_done(8)    │           │
          ▼                ▼                │           │
          └────────────────┼────────────────┘           │
                           ▼                            │
                    ┌───────────┐                      │
                    │ BYTE_ACK  │──────────────────────┘
                    └───────────┘ (ack_done, if more bits)
                                 │ (ack_done, if last bit)
                                 ▼
                           BYTE_IDLE
```

### 2.3 State Actions

| State | Bit Counter | Action | Next State |
|-------|-------------|--------|------------|
| BYTE_IDLE | 0 | Wait for command | BYTE_START (if cmd_start) |
| BYTE_START | 0 | Issue START to bit_ctrl | BYTE_ACK (after start_done) |
| BYTE_READ | 0→7 | Read 8 bits from bit_ctrl | BYTE_ACK (after 8 bits) |
| BYTE_WRITE | 0→7 | Write 8 bits via bit_ctrl | BYTE_ACK (after 8 bits) |
| BYTE_ACK | 8 | Handle ACK/NACK | BYTE_READ/WRITE (more) or BYTE_IDLE (done) |

### 2.4 Shift Register Operation

```verilog
// Shift register for data transfer
always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        shift_reg <= 8'h00;
        bit_cnt   <= 3'h0;
    end else begin
        case (state)
            BYTE_START: begin
                shift_reg <= txr;       // Load TXR into shift register
                bit_cnt   <= 3'h0;
            end
            BYTE_WRITE: begin
                if (bit_done) begin
                    shift_reg <= {shift_reg[6:0], 1'b0};  // Shift left
                    bit_cnt   <= bit_cnt + 1;
                end
            end
            BYTE_READ: begin
                if (bit_done) begin
                    shift_reg <= {shift_reg[6:0], sda_in};  // Shift in
                    bit_cnt   <= bit_cnt + 1;
                end
            end
            BYTE_ACK: begin
                rxack <= sda_in;  // Capture ACK/NACK
                bit_cnt <= 3'h0;
            end
        endcase
    end
end
```

---

## 3. Control Signal Truth Table

### 3.1 Command to FSM Input Mapping

| cmd_start | cmd_stop | cmd_read | cmd_write | Action |
|-----------|----------|----------|-----------|--------|
| 1 | 0 | 0 | 0 | Generate START only |
| 1 | 0 | 0 | 1 | START + write (TXR) |
| 1 | 0 | 1 | 0 | START + read |
| 0 | 1 | 0 | 0 | Generate STOP only |
| 0 | 0 | 0 | 1 | Write data (TXR) |
| 0 | 0 | 1 | 0 | Read data |
| 1 | 1 | 0 | 1 | START + write + STOP |
| 0 | 1 | 1 | 0 | Read + STOP |

### 3.2 FSM to Register File Interface

| Signal | Direction | Description |
|--------|-----------|-------------|
| `tip` | FSM → Reg | Transfer in progress (SR[1]) |
| `irq` | FSM → Reg | Interrupt request (sets SR[0]) |
| `done` | FSM → Reg | Transfer complete |
| `al` | FSM → Reg | Arbitration lost (SR[5]) |
| `rxack` | FSM → Reg | Received ACK/NACK (SR[7]) |
| `busy` | Bus → Reg | Bus busy (SR[6]) |

---

## 4. Timing Constraints

### 4.1 Clock Enable Usage

| FSM State | Clock Enable Used | Purpose |
|-----------|-------------------|---------|
| START_A | cnt1 | Hold SDA HIGH before START |
| START_B | cnt2 | SDA falling while SCL HIGH |
| START_C | cnt3 | SCL falling |
| START_D | cnt0 | Hold for setup |
| STOP_A | cnt1 | Setup SDA LOW, SCL LOW |
| STOP_B | cnt2 | SCL rising |
| STOP_C | cnt3 | SDA rising (STOP) |
| WR_A | cnt0 | Drive SDA data |
| WR_B | cnt1 | SCL rising |
| WR_C | cnt2 | Sample for arbitration |
| WR_D | cnt3 | SCL falling |
| RD_A | cnt0 | Release SDA |
| RD_B | cnt1 | SCL rising |
| RD_C | cnt2 | Sample SDA |
| RD_D | cnt3 | SCL falling, drive ACK |

### 4.2 Clock Stretch Handling

When `slave_wait` is asserted:
- Clock enables (cnt0-cnt3) are gated
- FSM remains in current state
- No state transition until `slave_wait` deasserts

```verilog
// Clock enable gating
assign cnt0_gated = cnt0 & ~slave_wait;
assign cnt1_gated = cnt1 & ~slave_wait;
assign cnt2_gated = cnt2 & ~slave_wait;
assign cnt3_gated = cnt3 & ~slave_wait;
```

---

## 5. Arbitration Integration

### 5.1 Arbitration Check Point

Arbitration is checked in state **WR_C**:
- Master has released SDA (expecting HIGH)
- Check if SDA is LOW (another master driving)
- If LOW, arbitration is lost

```verilog
// In i2c_bit_ctrl
always @(posedge clk) begin
    if (state == WR_C && cnt2) begin
        if (sda_oen && !sda_i_sync) begin
            arb_lost <= 1'b1;
            // FSM will transition to IDLE
        end
    end
end
```

### 5.2 Arbitration Loss Response

When `arb_lost` is detected:
1. Set `al` flag (SR[5])
2. Release SDA and SCL (`sda_oen=1`, `scl_oen=1`)
3. Transition to IDLE
4. Set `if` flag (SR[0]) to trigger interrupt
5. Host must clear via IACK

---

## 6. FSM Coverage Requirements

### 6.1 State Coverage

All states must be visited:
- Bit controller: 16 states (IDLE through WR_D)
- Byte controller: 5 states (IDLE through ACK)

### 6.2 Transition Coverage

All valid transitions must be exercised:
- See state transition tables above
- Include error paths (arbitration loss)

### 6.3 Coverage Goals

| Coverage Type | Target |
|---------------|--------|
| State coverage | 100% |
| Transition coverage | 100% |
| Arc coverage (state × condition) | 100% |
| FSM × bus condition cross | > 95% |

---

**Document Version**: 1.0  
**Created**: 2026-03-15  
**Author**: SilicogenAI