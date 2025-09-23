# Arbiter Core Specification

## Overview
The `arbiter_core` module is a configurable N-to-M crossbar arbiter that connects multiple masters to multiple slaves. It provides fair arbitration, transaction buffering, and supports both read and write operations with ID-based transaction tracking.

## Parameters

| Parameter | Default | Description |
|-----------|---------|-------------|
| `IN_NUM` | 32 | Number of input masters |
| `OUT_NUM` | 4 | Number of output slaves |
| `DATA_WIDTH` | 16 | Width of data bus in bits |
| `IN_ID_WIDTH` | 1 | Width of master ID field |
| `NO_IN_ID` | 0 | Disable ID usage (0=use ID, 1=no ID) |
| `ADDR_WIDTH` | 20 | Width of address bus in bits |
| `OUT_ADDR_OFFSET` | 0 | Address bit offset for slave selection |
| `VERB` | 0 | Verbosity level for debug |

## Interface

### Clock and Reset
- `i_clk`: System clock
- `i_rst_n`: Active-low asynchronous reset

### Master Release Control
- `mst_rls_ctrl[IN_NUM-1:0]`: Master release control enable
- `mst_rls[IN_NUM-1:0]`: Master release timing signals
- `o_ro_arb_core_err_sts[3:0]`: Error status output

### Master Interface (Downstream)
**Inputs from Masters:**
- `mst_wr[IN_NUM-1:0]`: Write request signals
- `mst_rd[IN_NUM-1:0]`: Read request signals  
- `mst_addr[IN_NUM-1:0][ADDR_WIDTH-1:0]`: Address buses
- `mst_wdata[IN_NUM-1:0][DATA_WIDTH-1:0]`: Write data buses
- `mst_id[IN_NUM-1:0][IN_ID_WIDTH-1:0]`: Master ID fields
- `mst_valid_ack[IN_NUM-1:0]`: Master acknowledgment of valid data

**Outputs to Masters:**
- `mst_valid[IN_NUM-1:0]`: Valid response data available
- `mst_valid_id[IN_NUM-1:0][IN_ID_WIDTH-1:0]`: Response ID fields
- `mst_rdata[IN_NUM-1:0][DATA_WIDTH-1:0]`: Read response data
- `mst_ack[IN_NUM-1:0]`: Transaction acknowledgment

### Slave Interface (Upstream)
**Outputs to Slaves:**
- `slv_wr[OUT_NUM-1:0]`: Write request signals
- `slv_rd[OUT_NUM-1:0]`: Read request signals
- `slv_addr[OUT_NUM-1:0][ADDR_WIDTH-1:0]`: Address buses
- `slv_wdata[OUT_NUM-1:0][DATA_WIDTH-1:0]`: Write data buses
- `slv_id[OUT_NUM-1:0][OUT_ID_WIDTH-1:0]`: Transaction ID fields
- `slv_valid_ack[OUT_NUM-1:0]`: Acknowledgment of valid responses

**Inputs from Slaves:**
- `slv_valid[OUT_NUM-1:0]`: Valid response data available
- `slv_valid_id[OUT_NUM-1:0][OUT_ID_WIDTH-1:0]`: Response ID fields
- `slv_rdata[OUT_NUM-1:0][DATA_WIDTH-1:0]`: Read response data
- `slv_ack[OUT_NUM-1:0]`: Transaction acknowledgment

## Architecture

### Block Diagram

```mermaid
flowchart TD
    subgraph "Masters"
        M0[Master 0]
        M1[Master 1]
        MN[Master N-1]
    end

    ADEC[Address Decoder]
    
    subgraph "Master Arbiters"
        MARB0[Master Arbiter 0]
        MARB1[Master Arbiter 1]
        MARBM[Master Arbiter M-1]
    end
    
    subgraph "Master FIFOs"
        MFIFO0[Master FIFO 0]
        MFIFO1[Master FIFO 1]
        MFIFOM[Master FIFO M-1]
    end

    subgraph "Slaves"
        S0[Slave 0]
        S1[Slave 1]
        SM[Slave M-1]
    end
    
    subgraph "Slave FIFOs"
        SFIFO0[Slave FIFO 0]
        SFIFO1[Slave FIFO 1]
        SFIFON[Slave FIFO N-1]
    end
    
    subgraph "Slave Arbiters"
        SARB0[Slave Arbiter 0]
        SARB1[Slave Arbiter 1]
        SARBN[Slave Arbiter N-1]
    end

    subgraph "Control"
        RCTRL[Release Control]
        ECTRL[Error Detection]
    end

    %% Request Path (Top to Bottom)
    M0 --> ADEC
    M1 --> ADEC
    MN --> ADEC
    
    ADEC --> MARB0
    ADEC --> MARB1
    ADEC --> MARBM
    
    MARB0 --> MFIFO0
    MARB1 --> MFIFO1
    MARBM --> MFIFOM
    
    MFIFO0 --> S0
    MFIFO1 --> S1
    MFIFOM --> SM
    
    %% Response Path (Bottom to Top)
    S0 --> SFIFO0
    S1 --> SFIFO1
    SM --> SFIFON
    
    SFIFO0 --> SARB0
    SFIFO1 --> SARB1
    SFIFON --> SARBN
    
    SARB0 --> M0
    SARB1 --> M1
    SARBN --> MN
    
    %% Control Connections
    RCTRL -.-> MARB0
    RCTRL -.-> MARB1
    RCTRL -.-> MARBM
    
    ECTRL -.-> MFIFO0
    ECTRL -.-> MFIFO1
    ECTRL -.-> MFIFOM
    ECTRL -.-> SFIFO0
    ECTRL -.-> SFIFO1
    ECTRL -.-> SFIFON

    classDef master fill:#e1f5fe,stroke:#01579b,stroke-width:2px
    classDef slave fill:#f3e5f5,stroke:#4a148c,stroke-width:2px
    classDef arbiter fill:#fff3e0,stroke:#e65100,stroke-width:2px
    classDef fifo fill:#e8f5e8,stroke:#1b5e20,stroke-width:2px
    classDef control fill:#ffebee,stroke:#b71c1c,stroke-width:2px
    
    class M0,M1,MN master
    class S0,S1,SM slave
    class MARB0,MARB1,MARBM,SARB0,SARB1,SARBN,ADEC arbiter
    class MFIFO0,MFIFO1,MFIFOM,SFIFO0,SFIFO1,SFIFON fifo
    class RCTRL,ECTRL control
```

### Address Decoding
- Slave selection is determined by address bits `[OUT_ADDR_OFFSET+:OUT_NUM_WIDTH]`
- When `OUT_ADDR_OFFSET=0`, all requests route to slave 0
- Address decoding supports up to `OUT_NUM` slaves

### Arbitration Strategy
- **Master-to-Slave Arbitration**: Round-robin arbitration among masters requesting the same slave
- **Slave-to-Master Response Routing**: ID-based routing of responses back to originating masters
- **Fair Access**: Each slave port has independent arbitration to prevent head-of-line blocking

### Transaction Buffering
- **Master FIFOs**: Each slave port has a FIFO (depth=3) storing pending transactions
- **Slave FIFOs**: Each master port has a FIFO (depth=3) storing pending responses
- **FIFO Contents**:
  - Master FIFO: `{RW_bit, ID, DATA, ADDR}`
  - Slave FIFO: `{ID, DATA}`

### ID Management
- **Input ID Width**: Configurable per master (`IN_ID_WIDTH`)
- **Output ID Width**: `IN_NUM_WIDTH + IN_ID_WIDTH - IN_ID_WIDTH*NO_IN_ID`
- **ID Composition**: `{master_index, original_master_id}`
- **Response Routing**: Upper bits of response ID identify target master

### Release Control Modes
1. **Arbiter-Controlled Release** (`mst_rls_ctrl=0`):
   - Transaction completes when acknowledged by slave
   - Automatic release after `mst_ack` assertion

2. **Master-Controlled Release** (`mst_rls_ctrl=1`):
   - Master explicitly controls transaction completion
   - Release occurs when `mst_rls` is asserted
   - Allows masters to hold arbitration longer

### Error Detection
The `o_ro_arb_core_err_sts` field indicates FIFO overflow/underflow conditions:
- `[0]`: Master FIFO write to full FIFO
- `[1]`: Master FIFO read from empty FIFO  
- `[2]`: Slave FIFO write to full FIFO
- `[3]`: Slave FIFO read from empty FIFO

## Operation Flow

### Write Transaction
1. Master asserts `mst_wr[i]` with address, data, and ID
2. Address decoder determines target slave index
3. Master arbiter grants access if slave FIFO not full
4. Transaction stored in master FIFO and `mst_ack[i]` asserted
5. Transaction forwarded to slave when FIFO head
6. Slave processes write and asserts `slv_ack`
7. Transaction removed from master FIFO

### Read Transaction  
1. Master asserts `mst_rd[i]` with address and ID
2. Address decoder determines target slave index
3. Master arbiter grants access if slave FIFO not full
4. Transaction stored in master FIFO and `mst_ack[i]` asserted
5. Read request forwarded to slave when FIFO head
6. Slave returns data with `slv_valid` and expanded ID
7. Response routed to correct master based on ID
8. Response stored in slave FIFO for target master
9. Master receives data via `mst_valid` and `mst_rdata`

### Outstanding Transaction Tracking
- Each master maintains outstanding transaction counter (`m_ocnt`)
- Counter increments on `mst_ack`, decrements on `mst_valid_ack`
- Provides visibility into pending transaction count per master

## Timing Requirements
- All signals are synchronous to `i_clk`
- Reset is asynchronous active-low
- Setup/hold times must be met relative to clock edge
- Pipeline stage can be enabled via `IN_PIPE` parameter for timing closure

## Constraints and Assumptions
1. **Master Release Constraint**: Only one `mst_rls` signal may be asserted per clock cycle
2. **SRAM Master Assumption**: Masters always accept response data (no backpressure)
3. **FIFO Depth**: Minimum depth of 3 required for proper operation
4. **Address Alignment**: No specific alignment requirements
5. **ID Uniqueness**: Master IDs should be unique within each master's transactions

## Configuration Examples

### Simple 4-to-1 Arbiter
```systemverilog
arbiter_core #(
    .IN_NUM(4),
    .OUT_NUM(1), 
    .DATA_WIDTH(32),
    .ADDR_WIDTH(32),
    .OUT_ADDR_OFFSET(0)
) simple_arb (...);
```

### Memory Controller Interface
```systemverilog
arbiter_core #(
    .IN_NUM(8),
    .OUT_NUM(4),
    .DATA_WIDTH(64), 
    .ADDR_WIDTH(40),
    .OUT_ADDR_OFFSET(30)  // Use bits [31:30] for slave select
) mem_arb (...);
```