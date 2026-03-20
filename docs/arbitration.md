# I²C Arbitration Specification

**Document Purpose**: Define arbitration detection, handling, and recovery mechanisms.

---

## 1. Multi-Master Arbitration Overview

### 1.1 Principle (NXP UM10204 Section 3.1.8)

Arbitration ensures only one master controls the bus when multiple masters attempt simultaneous transfers:

1. **Arbitration occurs on SDA** while SCL is HIGH
2. **Bit-by-bit comparison**: Each master compares what it drives vs. what it reads
3. **Loss condition**: Master drives HIGH but reads LOW → another master is driving → arbitration lost
4. **Immediate release**: Losing master must stop driving SDA and release the bus
5. **Automatic continuation**: Winning master continues transfer uninterrupted

### 1.2 Wired-AND Behavior

```
The I²C bus is wired-AND:

  Device A ──┬── Bus Line ──┬── Device B
             │              │
           Pull-up        Pull-up
           Resistor       Resistor

Truth table:
  A drives  |  B drives  |  Bus state
  ----------+------------+------------
     0      |     0      |     0
     0      |     1      |     0      ← A wins arbitration
     1      |     0      |     0      ← B wins arbitration
     1      |     1      |     1

"0 wins" = LOW dominates (can pull bus LOW)
"1 loses" = HIGH requires no other device pulling LOW
```

---

## 2. Arbitration Detection Logic

### 2.1 Detection Circuit

```verilog
module i2c_arb_detect (
    input  wire clk,
    input  wire rst_n,
    input  wire sda_chk,      // Check window (SCL HIGH phase)
    input  wire sda_oen,      // Output enable (1=released, 0=driving)
    input  wire sda_i_sync,   // Synchronized SDA input
    output reg  arb_lost      // Arbitration lost flag
);

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        arb_lost <= 1'b0;
    end else if (sda_chk && sda_oen && !sda_i_sync) begin
        // We released SDA (expecting HIGH via pull-up)
        // But SDA is LOW (another master is pulling it down)
        // Therefore: we lost arbitration
        arb_lost <= 1'b1;
    end
end

endmodule
```

### 2.2 SDA Check Window

The `sda_chk` signal defines when arbitration checking is valid:

```
         ┌───────────────────────┐
SCL:     │                       │
     ────┘                       └────

         │<- sda_chk window ---->│
         │                       │
         └───── SDA stable ──────┘

sda_chk = (state == WR_C) && cnt2
         (SCL HIGH midpoint during write)
```

### 2.3 Detection Timing

```
Cycle    0     1     2     3     0     1     2     3
       ┌───┬───┬───┬───┬───┬───┬───┬───┐
SCL    │ 0 │ 0 │ 1 │ 1 │ 0 │ 0 │ 1 │ 1 │ (generated)
       └───┴───┴───┴───┴───┴───┴───┴───┘
               ↑               ↑
           cnt2=1           cnt2=1
         (sda_chk)        (sda_chk)

       ┌───┬───┬───┬───┬───┬───┬───┬───┐
sda_chk│ 0 │ 0 │ 1 │ 0 │ 0 │ 0 │ 1 │ 0 │
       └───┴───┴───┴───┴───┴───┴───┴───┘

Master A:
       ┌───┬───┬───┬───┬───┬───┬───┬───┐
SDA_oen│ 1 │ 1 │ 1 │ 1 │ 1 │ 1 │ 1 │ 1 │ (released, expecting HIGH)
       └───┴───┴───┴───┴───┴───┴───┴───┘

Master B:
       ┌───┬───┬───┬───┬───┬───┬───┬───┐
SDA_oen│ 0 │ 0 │ 0 │ 0 │ 0 │ 0 │ 0 │ 0 │ (driving LOW)
       └───┴───┴───┴───┴───┴───┴───┴───┘

Bus SDA:
       ┌───┬───┬───┬───┬───┬───┬───┬───┐
       │ 0 │ 0 │ 0 │ 0 │ 0 │ 0 │ 0 │ 0 │ (wired-AND = LOW)
       └───┴───┴───┴───┴───┴───┴───┴───┘

Master A detection:
       ┌───┬───┬───┬───┬───┬───┬───┬───┐
arb    │ 0 │ 0 │ 1 │ 0 │ 0 │ 0 │ 0 │ 0 │ (detected at cnt2!)
_lost  └───┴───┴───┴───┴───┴───┴───┴───┘
               ↑
        sda_chk && sda_oen && !sda_i
```

---

## 3. Arbitration Scenarios

### 3.1 Scenario 1: Different Slave Addresses

```
Master A: START | addr1 + W | data | ...
Master B: START | addr2 + W | data | ...

Both start simultaneously, transmit addresses bit-by-bit.
First differing bit determines loser.

Example: addr1 = 0x50 (010 1000 0)
         addr2 = 0x60 (011 0000 0)

Bit:        START | A6 | A5 | A4 | A3 | A2 | A1 | A0 | W |
Master A:    S    | 0  | 1  | 0  | 1  | 0  | 0  | 0  | 0 |
Master B:    S    | 0  | 1  | 1  | 0  | 0  | 0  | 0  | 0 |
Bus:         S    | 0  | 1  | 0  | 0  | 0  | 0  | 0  | 0 |
                               ↑
                      Master B loses here:
                      B drives 1, bus reads 0
```

### 3.2 Scenario 2: Same Address, Different Data

```
Master A: START | addr + W | data1 | ...
Master B: START | addr + W | data2 | ...

Both have same target, but different data.
Arbitration occurs during data phase.

Example: data1 = 0x55 (0101 0101)
         data2 = 0xAA (1010 1010)

Bit:        addr+W | D7 | D6 | D5 | D4 | D3 | D2 | D1 | D0 |
Master A:     ✓   | 0  | 1  | 0  | 1  | 0  | 1  | 0  | 1  |
Master B:     ✓   | 1  | 0  | 1  | 0  | 1  | 0  | 1  | 0  |
Bus:          ✓   | 0  | 0  | 0  | 0  | 0  | 0  | 0  | 0  |
                    ↑
           Master B loses immediately:
           B drives 1, A drives 0, bus = 0
```

### 3.3 Scenario 3: Read vs Write

```
Master A: START | addr + W | data | ...  (write)
Master B: START | addr + R | ...         (read)

Both address same slave, different direction.
R/W bit determines winner.

Bit:        addr  | R/W |
Master A:   ✓     |  0  |  (write)
Master B:   ✓     |  1  |  (read)
Bus:        ✓     |  0  |  (wired-AND)
                      ↑
             Master B loses:
             B drives 1 (read), bus reads 0 (write)

Result: Write operation wins.
```

---

## 4. Arbitration Loss Handling

### 4.1 Immediate Actions

When arbitration is lost:

1. **Set AL flag**: `SR[5] <= 1'b1`
2. **Set IF flag**: `SR[0] <= 1'b1` (interrupt pending)
3. **Release SDA**: `sda_oen <= 1'b1`
4. **Release SCL**: `scl_oen <= 1'b1`
5. **Reset FSM**: Bit controller → IDLE, Byte controller → IDLE
6. **Trigger interrupt**: If `IEN=1`, `irq <= 1'b1`

### 4.2 Hardware Response Flow

```
                    ┌─────────────┐
                    │ arb_lost=1  │
                    └──────┬──────┘
                           │
        ┌──────────────────┼──────────────────┐
        │                  │                  │
        ▼                  ▼                  ▼
  ┌───────────┐     ┌───────────┐     ┌───────────┐
  │ Set AL    │     │ Release   │     │ FSM →     │
  │ in SR     │     │ SDA/SCL   │     │ IDLE      │
  └─────┬─────┘     └─────┬─────┘     └─────┬─────┘
        │                 │                 │
        └─────────────────┼─────────────────┘
                          │
                          ▼
                   ┌───────────┐
                   │ Set IF    │
                   │ (irq if   │
                   │  IEN=1)   │
                   └─────┬─────┘
                         │
                         ▼
                  Wait for host
                  to handle
```

### 4.3 Software Recovery Sequence

```
1. Read SR → detect AL=1
2. Write CR with IACK=1 → clear AL and IF flags
3. Wait for BUSY=0 (other master's STOP detected)
4. Retry the transfer

Code example:
    if (read_sr() & SR_AL) {
        write_cr(CR_IACK);       // Clear flags
        while (read_sr() & SR_BUSY);  // Wait for bus free
        retry_transfer();        // Attempt again
    }
```

---

## 5. Status Codes

### 5.1 Arbitration-Related Status (per I²C spec)

| Code | Condition | Description |
|------|-----------|-------------|
| 0x38 | Data byte transmitted, arbitration lost | Master lost during data phase |
| 0x68 | Arbitration lost, addressed as slave (SLA+W) | Lost and received our address |
| 0x78 | Arbitration lost, general call received | Lost and received general call |
| 0xB0 | Arbitration lost, addressed as slave (SLA+R) | Lost and received our address for read |

**Note**: Our design implements master-only mode, so codes 0x68, 0x78, 0xB0 do not apply. Only 0x38-equivalent condition (AL flag) is used.

### 5.2 Our Status Register Mapping

| SR Bit | Name | Condition |
|--------|------|-----------|
| SR[7] | RxACK | 0 = slave ACKed, 1 = slave NACKed |
| SR[6] | BUSY | 1 = START detected, no STOP yet |
| SR[5] | AL | 1 = arbitration lost |
| SR[1] | TIP | 1 = transfer in progress |
| SR[0] | IF | 1 = interrupt pending |

---

## 6. Test Scenarios for Arbitration

### 6.1 Required Test Cases

| Test | Description | Expected Result |
|------|-------------|-----------------|
| arb_loss_address | Two masters, different addresses | Loser detected during address phase |
| arb_loss_data | Two masters, same address, different data | Loser detected during data phase |
| arb_loss_recovery | After loss, loser retries | Successful retry after bus free |
| arb_no_loss | Two masters, same data | No arbitration loss detected |
| arb_multiple | Three masters competing | Correct winner determined |

### 6.2 BFM Configuration for Arbitration Tests

```systemverilog
// In testbench
initial begin
    // Configure two master controllers
    master_a.set_address(7'h50);
    master_b.set_address(7'h60);
    
    // Start both simultaneously
    fork
        master_a.write(data_a);
        master_b.write(data_b);
    join
    
    // Check arbitration result
    assert(master_a.sr_al ^ master_b.sr_al);  // Exactly one lost
end
```

---

## 7. Design Considerations

### 7.1 Synchronization Requirements

SDA input must be synchronized before arbitration check:

```verilog
// In i2c_bus_sync
always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        sda_sync <= 2'b11;  // Default HIGH (bus idle)
    end else begin
        sda_sync <= {sda_sync[0], sda_i};  // Double-flop
    end
end

assign sda_i_sync = sda_sync[1];
```

### 7.2 Timing Margin

Arbitration detection must complete within one SCL HIGH period:
- Detection occurs at cnt2 (SCL HIGH midpoint)
- AL flag set by next clock edge
- Total latency: 1 system clock cycle

### 7.3 Preventing False Positives

Arbitration check is gated:
- Only during write operations (sda_chk)
- Only during SCL HIGH phase (cnt2)
- Not during START/STOP conditions
- Not during read operations (we're not driving)

---

## 8. Assertion Properties

### 8.1 SVA Properties

```systemverilog
// Arbitration loss detection
property p_arb_detect;
    @(posedge clk)
    (sda_chk && sda_oen && !sda_i_sync) |-> ##1 arb_lost;
endproperty

// Bus release after arbitration loss
property p_arb_release;
    @(posedge clk)
    arb_lost |-> ##[0:1] (sda_oen && scl_oen);
endproperty

// FSM returns to IDLE after arbitration loss
property p_arb_fsm_idle;
    @(posedge clk)
    arb_lost |-> ##[0:3] (bit_ctrl_state == IDLE);
endproperty

// AL flag set within 1 cycle of detection
property p_al_flag_timing;
    @(posedge clk)
    arb_lost |-> ##1 sr_al;
endproperty

assert property (p_arb_detect);
assert property (p_arb_release);
assert property (p_arb_fsm_idle);
assert property (p_al_flag_timing);
```

---

**Document Version**: 1.0  
**Created**: 2026-03-15  
**Author**: SilicogenAI