# AMBA APB Master and Slave (SystemVerilog)

An AMBA APB (Advanced Peripheral Bus) master and a 16-entry memory-mapped slave, with a
self-checking testbench that runs the master against the slave.

## Files

| File | Contents |
|---|---|
| `apb_master.sv` | Master FSM (IDLE → SETUP → ACCESS). Latches address, data and strobes when `transfer_i` is seen, waits for `PREADY`, captures `PRDATA` and `PSLVERR`. |
| `apb_slave.sv` | Slave with a 16 × `DATA_WIDTH` register memory, zero-wait-state `PREADY`, `PSLVERR` on out-of-range addresses (the access is then blocked). |
| `apb_master_slave_tb.sv` | Self-checking test: writes all 16 locations, reads them back, checks `PSLVERR` on an out-of-range write, and checks that the bus stays stable from SETUP to ACCESS. |
| `apb_slave_tb.sv` | Class-based constrained-random testbench for the slave (needs a simulator with full SystemVerilog class support, e.g. QuestaSim). |
| [`docs/apb_slave.md`](docs/apb_slave.md) | Slave documentation and FSM diagram. |

## Run

```sh
iverilog -g2012 -o apb_tb apb_master.sv apb_slave.sv apb_master_slave_tb.sv
vvp -n apb_tb
# PASS: 16 writes, 16 read-backs, PSLVERR on out-of-range access
```

## Limitations

- The master returns to IDLE after every transfer, so back-to-back transfers take an extra cycle.
- The slave has no wait states, and `PSTRB` from the master is not used by the slave.
