# Simplified Arbiter Block Diagram

```mermaid
graph TB
    subgraph Masters
        M0[Master 0]
        M1[Master 1]
        MN[Master N]
    end
    
    subgraph "Arbiter Core"
        ADDR[Address Decode]
        ARB[Arbiters]
        FIFO[FIFOs]
    end
    
    subgraph Slaves
        S0[Slave 0]
        S1[Slave 1]
        SM[Slave M]
    end
    
    M0 --> ADDR
    M1 --> ADDR
    MN --> ADDR
    
    ADDR --> ARB
    ARB --> FIFO
    
    FIFO --> S0
    FIFO --> S1
    FIFO --> SM
    
    S0 --> ARB
    S1 --> ARB
    SM --> ARB
```