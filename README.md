# Synchronous FIFO (SystemVerilog)

Parameterized single-clock FIFO in SystemVerilog, verified with a self-checking, queue-based testbench.

## Overview

A synchronous FIFO that uses an extra wrap bit on the read and write pointers for full/empty detection. It supports simultaneous read and write (including a write on a full FIFO when a read happens in the same cycle) and has a registered read output. The design is verified with a self-checking testbench that compares every cycle against a queue-based reference model, with coverage of corner cases such as full, empty, wrap-around and mid-operation reset.

## Features

- Parameterized data width and depth
- Wrap-bit full/empty detection (pointers are `$clog2(DEPTH)+1` bits wide)
- Simultaneous read and write
- Registered read data
- Synchronous, active-high reset
- Elaboration-time check that `DEPTH` is a power of 2 and at least 2

## Parameters

| Parameter    | Default | Description                                   |
|--------------|---------|-----------------------------------------------|
| `DATA_WIDTH` | 8       | Width of the data bus                         |
| `DEPTH`      | 16      | Number of entries (power of 2, at least 2)    |

## Ports

| Port    | Direction | Width        | Description                                      |
|---------|-----------|--------------|--------------------------------------------------|
| `clk`   | input     | 1            | Clock                                            |
| `reset` | input     | 1            | Synchronous, active-high reset                   |
| `wr_en` | input     | 1            | Write request                                    |
| `rd_en` | input     | 1            | Read request                                     |
| `wdata` | input     | `DATA_WIDTH` | Write data                                       |
| `rdata` | output    | `DATA_WIDTH` | Read data, valid one cycle after an accepted read |
| `empty` | output    | 1            | FIFO holds no data                               |
| `full`  | output    | 1            | FIFO holds `DEPTH` entries                       |

## Behavior

- **Write when not full:** data is stored and the write pointer advances.
- **Write when full:** ignored, unless a read is accepted in the same cycle, in which case the write is accepted and the FIFO stays full.
- **Read when not empty:** `rdata` is updated on the next clock edge and the read pointer advances.
- **Read when empty:** ignored.
- **Simultaneous read and write:** both are performed in the same cycle.
- **Reset:** clears both pointers and `rdata`; the FIFO becomes empty.

## Design Notes

Both pointers are one bit wider than the memory address. The lower bits index the memory; the extra MSB tracks how many times the pointer has wrapped.

```
empty = (wr_ptr == rd_ptr)
full  = (wr_ptr[MSB] != rd_ptr[MSB]) && (wr_ptr[MSB-1:0] == rd_ptr[MSB-1:0])
```

For `DEPTH = 16`, pointers are 5 bits wide: if the lower 4 bits match, the FIFO is empty when the MSBs are equal and full when they differ.

## Repository Structure

```
.
├── README.md
├── LICENSE
├── .gitignore
├── rtl/
│   └── sync_fifo.sv
├── tb/
│   └── sync_fifo_tb1.sv
└── docs/
    └── (waveforms, block diagram)
```

## Simulation

ModelSim / Questa:

```bash
vlog -sv rtl/sync_fifo.sv tb/sync_fifo_tb1.sv
vsim -c sync_fifo_tb1 -do "run -all; quit"
```

Verilator (v5+):

```bash
verilator --binary --timing rtl/sync_fifo.sv tb/sync_fifo_tb1.sv --top-module sync_fifo_tb1
./obj_dir/Vsync_fifo_tb1
```

The testbench prints `TEST PASSED` or `TEST FAILED` along with coverage counters. It also writes a waveform dump (`.vcd`).

## Verification

The testbench is self-checking and uses a SystemVerilog queue as the reference model. It checks `empty`, `full` and read data against the model on every cycle.

Directed and random tests:

- State after reset
- Fill to full, then overflow attempts
- Simultaneous read/write while full
- Drain to empty, then underflow attempts
- Simultaneous read/write starting from empty
- Pointer wrap-around over many laps
- Single write followed by single read
- Random traffic at several read/write ratios (balanced, mostly full, mostly empty, always both)
- Reset in the middle of operation

### Results (DATA_WIDTH = 8, DEPTH = 16)

```
Checks run          : 55988
Cycles at full      : 3535
Cycles at empty     : 3123
Write on full       : 2559
Read on empty       : 2279
Simul rd/wr @ full  : 504
Simul rd/wr @ empty : 379
Simul rd/wr @ mid   : 7376
TEST PASSED
```



## License

MIT
