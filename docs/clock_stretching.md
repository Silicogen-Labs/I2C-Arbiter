# I²C Clock Stretching Specification

**Document Purpose**: Define clock stretching detection, handling, and integration with the controller.

---

## 1. Clock Stretching Overview

### 1.1 Mechanism (NXP UM10204 Section 3.1.9)

Clock stretching allows a slave device to pause the master by holding SCL LOW:

1. **Master releases SCL HIGH** (stops driving, scl_oen=1)
2. **Slave holds SCL LOW** (continues pulling SCL down)
3. **Master detects stretch** (released SCL but input still LOW)
4. **Master waits** (stalls clock generation, no timeout per spec)
5. **Slave releases SCL** (when ready to continue)
6. **Master resumes** (normal clock generation continues)

### 1.2 Why Slaves Stretch

| Slave Type | Stretch Reason | Typical Duration |
|------------|----------------|------------------|
| EEPROM | Write cycle time | 5-10 ms |
| Temperature sensor | Conversion time | 100-500 ms |
| RTC | Time update | 1-10 µs |
| Microcontroller slave | Interrupt processing | Variable |
| General | Data preparation | Variable |

### 1.3 Bus Behavior

```
Without Clock Stretching:
Master SCL:   ___/‾‾‾‾‾‾\___/‾‾‾‾‾‾\___/‾‾‾‾‾‾\___
Bus SCL:      ___/‾‾‾‾‾‾\___/‾‾‾‾‾‾\___/‾‾‾‾‾‾\___

With Clock Stretching:
Master SCL:   ___/‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾\___/‾‾‾‾‾‾\___
                    (master released)
Slave hold:         ____________________
Bus SCL:      ___/                      \___/‾‾‾‾‾‾\___
                    (slave held LOW)

Detection point: master released (scl_oen=1) but bus still LOW (scl_i=0)
```

---

## 2. Detection Logic

### 2.1 Basic Detection

```verilog
// Simple detection: master released, bus still LOW
assign slave_wait = scl_oen & ~scl_i_sync;
```

### 2.2 Enhanced Detection with Edge Sensitivity

```verilog
module i2c_clock_stretch_detect (
    input  wire clk,
    input  wire rst_n,
    input  wire scl_oen,       // SCL output enable (1=released)
    input  wire scl_i_sync,    // Synchronized SCL input
    output reg  slave_wait     // Clock stretch detected
);

reg scl_oen_d;  // Previous cycle scl_oen

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        scl_oen_d  <= 1'b1;
        slave_wait <= 1'b0;
    end else begin
        scl_oen_d <= scl_oen;
        
        // Detect on rising edge of scl_oen while SCL is LOW
        // Or continue waiting until SCL goes HIGH
        slave_wait <= (scl_oen & ~scl_oen_d & ~scl_i_sync) ||
                      (slave_wait & ~scl_i_sync);
    end
end

endmodule
```

### 2.3 Detection Timing Diagram

```
                ┌───────────────────────────────────────┐
clk:            │   │   │   │   │   │   │   │   │   │   │
                └───┴───┴───┴───┴───┴───┴───┴───┴───┴───┘

                ┌───────────────────────────┐
scl_oen:        │                           │ (master released)
                └───────────────────────────┘
                     │
                     │ rising edge detected

                ────────────────────────────────┐
scl_i (bus):                                    │ (slave still holding LOW)
                ────────────────────────────────┘

                ────────────────────────┐
slave_wait:                             └──────────────── (stalled until scl_i=1)
                                        │
                         detection     │   cleared when scl_i=1
                              ↓        ↓
```

---

## 3. Integration with Clock Generator

### 3.1 Prescaler Stalling

The clock generator stalls when `slave_wait` is asserted:

```verilog
module i2c_clock_gen (
    input  wire clk,
    input  wire rst_n,
    input  wire [15:0] prescale,
    input  wire slave_wait,    // Clock stretch stall
    output reg  cnt0,
    output reg  cnt1,
    output reg  cnt2,
    output reg  cnt3
);

reg [15:0] counter;
reg [1:0]  phase;
wire       tick;

// Prescaler counter - stalls on slave_wait
always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        counter <= 16'h0000;
    end else if (!slave_wait) begin
        if (counter == prescale)
            counter <= 16'h0000;
        else
            counter <= counter + 1;
    end
    // If slave_wait, counter holds current value
end

assign tick = (counter == prescale) && !slave_wait;

// Phase counter - advances on tick
always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        phase <= 2'b00;
    end else if (tick) begin
        phase <= phase + 1;
    end
end

// Clock enable generation
always @(*) begin
    cnt0 = (phase == 2'b00) && tick;
    cnt1 = (phase == 2'b01) && tick;
    cnt2 = (phase == 2'b10) && tick;
    cnt3 = (phase == 2'b11) && tick;
end

endmodule
```

### 3.2 Effect on Clock Timing

```
Normal Operation:
                 ┌───┐   ┌───┐   ┌───┐   ┌───┐
cnt0-3 ticks:    │   │   │   │   │   │   │   │
             ────┘   └───┘   └───┘   └───┘   └────
                 cnt0    cnt1    cnt2    cnt3

                 ┌───┐       ┌───┐
SCL (bus):       │   │       │   │
             ────┘   └───────┘   └───────────────


With Clock Stretching:
                 ┌───┐   ┌───┐   [stalled]   ┌───┐   ┌───┐
cnt0-3 ticks:    │   │   │   │               │   │   │   │
             ────┘   └───┘                   └───┘   └───┘
                 cnt0    cnt1    (wait)      cnt2    cnt3

                 ┌───┐   ┌───┐   ┌───────────────────┐   ┌───┐
SCL (master):    │   │   │   │   │                   │   │   │
             ────┘   └───┘   └───┘                   └───┘   └───
                                     ↑
                             master released

                 ┌───┐   ┌───┐   ┌────────────┐       ┌───┐
SCL (bus):       │   │   │   │   │ slave hold │       │   │
             ────┘   └───┘   └───┘            └───────┘   └───
                                     ↑           ↑
                              stretch begins   stretch ends

slave_wait:                          ────────────
             ─────────────────────────┘          └─────────────
```

---

## 4. Integration with Bit Controller

### 4.1 FSM Stalling

The bit controller FSM stalls in SCL-HIGH states during clock stretching:

```verilog
// In i2c_bit_ctrl
always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        state <= IDLE;
    end else if (!slave_wait) begin
        // Normal state transitions
        case (state)
            WR_A: if (cnt1) state <= WR_B;
            WR_B: if (cnt2) state <= WR_C;
            WR_C: if (cnt3) state <= WR_D;
            WR_D: state <= IDLE;
            // ... other states
        endcase
    end
    // If slave_wait, state holds (FSM stalled)
end
```

### 4.2 States Affected by Clock Stretching

| State | SCL Condition | Effect of Stretching |
|-------|---------------|----------------------|
| START_B | SCL HIGH | Stalled until SCL rises |
| START_C | SCL LOW→HIGH | Stalled if SCL held LOW |
| WR_B | SCL LOW→HIGH | Stalled if SCL held LOW |
| WR_C | SCL HIGH | Stalled until SCL rises |
| RD_B | SCL LOW→HIGH | Stalled if SCL held LOW |
| RD_C | SCL HIGH | Stalled until SCL rises |
| STOP_B | SCL LOW→HIGH | Stalled if SCL held LOW |

### 4.3 No State Corruption

Clock stretching does not corrupt FSM state:
- FSM simply waits (holds current state)
- No transitions occur while `slave_wait=1`
- No signals change during wait
- Normal operation resumes when stretch ends

---

## 5. Slave BFM Clock Stretching Model

### 5.1 BFM Parameters

```systemverilog
module i2c_slave_bfm #(
    parameter STRETCH_EN   = 0,      // Enable clock stretching
    parameter STRETCH_CYC  = 100,    // Stretch duration (system clocks)
    parameter STRETCH_POINT = 0      // 0=after ACK, 1=after data, 2=random
) (
    input  wire clk,
    input  wire rst_n,
    inout  wire scl,
    inout  wire sda
);
```

### 5.2 Stretch Points

| Stretch Point | Description | When Stretch Occurs |
|---------------|-------------|---------------------|
| STRETCH_AFTER_ACK | After ACK bit | Slave holds SCL LOW after sending ACK |
| STRETCH_AFTER_DATA | After data byte | Slave holds SCL LOW after receiving/sending data |
| STRETCH_RANDOM | Random | Slave stretches at random intervals |

### 5.3 BFM Stretch Implementation

```systemverilog
// Inside BFM
reg [15:0] stretch_counter;
reg        stretching;

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        stretching <= 1'b0;
        stretch_counter <= 16'h0000;
    end else begin
        if (STRETCH_EN && stretch_condition && !stretching) begin
            // Start stretching
            stretching <= 1'b1;
            stretch_counter <= STRETCH_CYC;
        end else if (stretching) begin
            // Continue stretching
            if (stretch_counter > 0)
                stretch_counter <= stretch_counter - 1;
            else
                stretching <= 1'b0;  // Done stretching
        end
    end
end

// Drive SCL LOW during stretch
assign scl = stretching ? 1'b0 : 1'bz;
```

---

## 6. Test Scenarios

### 6.1 Required Test Cases

| Test | Stretch Duration | Expected Result |
|------|------------------|-----------------|
| clock_stretch_none | 0 cycles | Normal transfer, no stall |
| clock_stretch_short | 50 cycles | Brief stall, transfer completes |
| clock_stretch_medium | 200 cycles | Notable stall, transfer completes |
| clock_stretch_long | 1000 cycles | Extended stall, transfer completes |
| clock_stretch_variable | 50/200/1000 | Multiple stretches, all handled |
| clock_stretch_continuous | Multiple stretches | Back-to-back stretches handled |

### 6.2 Test Configuration

```systemverilog
// Test: clock_stretch_medium
initial begin
    // Configure BFM
    slave_bfm.stretch_enable = 1;
    slave_bfm.stretch_cycles = 200;
    slave_bfm.stretch_point = STRETCH_AFTER_ACK;
    
    // Perform transfer
    host_write(7'h50, 8'h55);
    
    // Verify transfer completed
    assert(slave_bfm.write_data[0] == 8'h55);
    assert(dut.sr_al == 0);  // No arbitration loss
end
```

### 6.3 Waveform Verification Points

```
1. slave_wait asserts when master releases SCL but SCL stays LOW
2. Clock enables (cnt0-3) stop advancing during slave_wait
3. FSM state holds during slave_wait
4. slave_wait deasserts when SCL goes HIGH
5. Normal operation resumes
6. No data corruption
7. Transfer completes successfully
```

---

## 7. Watchdog Timer (Recommended)

### 7.1 Purpose

The I²C spec has no timeout for clock stretching. A misbehaving or disconnected slave could hold SCL LOW indefinitely, hanging the system. A watchdog provides protection.

### 7.2 Implementation

```verilog
// Optional watchdog timer
module i2c_stretch_watchdog #(
    parameter TIMEOUT_CYCLES = 16'd50000  // ~1ms at 50MHz
) (
    input  wire clk,
    input  wire rst_n,
    input  wire slave_wait,
    output reg  stretch_timeout
);

reg [15:0] counter;

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        counter <= 16'h0000;
        stretch_timeout <= 1'b0;
    end else begin
        if (!slave_wait) begin
            counter <= 16'h0000;
            stretch_timeout <= 1'b0;
        end else if (counter < TIMEOUT_CYCLES) begin
            counter <= counter + 1;
        end else begin
            stretch_timeout <= 1'b1;  // Timeout!
        end
    end
end

endmodule
```

### 7.3 Watchdog Integration

```verilog
// In i2c_controller_top
wire stretch_timeout;

i2c_stretch_watchdog #(
    .TIMEOUT_CYCLES(16'd50000)  // 1ms timeout
) watchdog (
    .clk(clk),
    .rst_n(rst_n),
    .slave_wait(slave_wait),
    .stretch_timeout(stretch_timeout)
);

// Optional: expose timeout status
assign stretch_error = stretch_timeout;
```

---

## 8. Assertion Properties

### 8.1 SVA Properties

```systemverilog
// Clock stretch detection
property p_stretch_detect;
    @(posedge clk)
    (scl_oen && !scl_i_sync) |-> ##1 slave_wait;
endproperty

// FSM stalls during stretch
property p_fsm_stall;
    @(posedge clk)
    slave_wait |-> $stable(bit_ctrl_state);
endproperty

// Clock enables stall during stretch
property p_clk_en_stall;
    @(posedge clk)
    slave_wait |-> (!cnt0 && !cnt1 && !cnt2 && !cnt3);
endproperty

// Stretch ends when SCL goes HIGH
property p_stretch_end;
    @(posedge clk)
    (slave_wait && scl_i_sync) |-> ##1 !slave_wait;
endproperty

assert property (p_stretch_detect);
assert property (p_fsm_stall);
assert property (p_clk_en_stall);
assert property (p_stretch_end);
```

---

## 9. Design Checklist

- [ ] `slave_wait` detection logic implemented
- [ ] Prescaler stalls on `slave_wait`
- [ ] FSM stalls on `slave_wait`
- [ ] No state corruption during stall
- [ ] Normal operation resumes after stretch
- [ ] BFM configurable for various stretch scenarios
- [ ] Tests cover all stretch durations
- [ ] Watchdog timer considered (optional)
- [ ] SVA assertions pass

---

**Document Version**: 1.0  
**Created**: 2026-03-15  
**Author**: SilicogenAI