# Asynchronous FIFO

An asynchronous FIFO (First-In, First-Out) data buffer for safely transferring
data between two unrelated or different-frequency clock domains.

![Asynchronous FIFO block diagram](asynchronous-fifo-block-diagram.gif)

## Overview

This project implements a parameterizable, dual-clock FIFO in SystemVerilog.
Data is written on `wclk` and read on `rclk`. The design uses Gray-coded read
and write pointers and two-stage synchronizers to reduce metastability risk
during clock-domain crossing.

The default configuration provides:

- 8 FIFO locations
- 8-bit data words
- Independent read and write clocks
- Independent active-low resets
- Registered full and empty flags

## Features

- Binary-to-Gray and Gray-to-binary pointer conversion
- Two-flip-flop pointer synchronization
- Separate write and read pointer logic
- Extra pointer bit for full/empty wrap-around detection
- Registered FIFO memory interface
- Parameterizable depth and data width
- SystemVerilog self-checking testbench
- Waveform dump generation for GTKWave or another VCD viewer

## Architecture

| Module | Clock domain | Responsibility |
|---|---|---|
| `synchronizer` | Destination clock | Synchronizes a pointer across one clock domain |
| `wptr_handler` | `wclk` | Generates the write pointer and `full` flag |
| `rptr_handler` | `rclk` | Generates the read pointer and `empty` flag |
| `fifo_mem` | `wclk` / `rclk` | Stores and retrieves FIFO data |
| `asynchronous_fifo` | Both | Instantiates and connects all FIFO components |

### Clock-Domain Crossing

Each pointer is Gray-coded before crossing to the other clock domain. Gray
coding ensures that only one pointer bit changes between adjacent pointer
values, reducing the chance that an incorrectly sampled multibit pointer
causes a false full or empty condition.

The receiving domain registers each incoming Gray pointer twice. The
destination clock and reset are used for each two-stage synchronizer.

### Full and Empty Detection

Pointers contain `PTR_WIDTH + 1` bits, where `PTR_WIDTH = $clog2(DEPTH)`.
The extra MSB distinguishes a full FIFO from an empty FIFO after the pointers
wrap around:

- `full`: The next write pointer is in the same location as the synchronized
  read pointer, but its wrap-around MSB differs.
- `empty`: The synchronized write pointer equals the next read pointer.

The memory is written only when `w_en` is asserted and `full` is not asserted.
The memory is read only when `r_en` is asserted and `empty` is not asserted.

## Interface

### Top Module

```systemverilog
module asynchronous_fifo #(
    parameter DEPTH = 8,
    parameter DATA_WIDTH = 8
) (
    input  logic                  wclk,
    input  logic                  wrst_n,
    input  logic                  rclk,
    input  logic                  rrst_n,
    input  logic                  w_en,
    input  logic                  r_en,
    input  logic [DATA_WIDTH-1:0] data_in,
    output logic                  full,
    output logic                  empty,
    output logic [DATA_WIDTH-1:0] data_out
);
```

| Signal | Direction | Description |
|---|---|---|
| `wclk` | Input | Write clock |
| `wrst_n` | Input | Active-low asynchronous write-domain reset |
| `rclk` | Input | Read clock |
| `rrst_n` | Input | Active-low asynchronous read-domain reset |
| `w_en` | Input | Write enable; write occurs only when not full |
| `r_en` | Input | Read enable; read occurs only when not empty |
| `data_in` | Input | Data written to the FIFO |
| `full` | Output | Asserted when the FIFO cannot accept another write |
| `empty` | Output | Asserted when the FIFO has no data to read |
| `data_out` | Output | Combinational memory output for the current read pointer |

> The reset signals should be asserted in both clock domains and deasserted
> synchronously from their respective domain perspective.

## Testbench

`async_fifo_tb.sv` uses:

- A 50 MHz write clock: 20 ns period
- A 70 ns read clock: approximately 14.29 MHz
- A dynamic SystemVerilog queue as a scoreboard
- Two independent stimulus processes for writes and reads
- Random test data
- FIFO overflow and underflow checks
- Data mismatch and occupancy checks
- End-of-test `empty`, queue, and error-count checks

The testbench performs an initial fill/drain cycle, random writes, interleaved
writes, continuous reads, and final scoreboard verification.

### Verification Flow

1. Initialize and assert both resets.
2. Release the write reset and generate write traffic.
3. Release the read reset and wait for write-domain data to synchronize.
4. Read from the FIFO on `rclk`.
5. Compare each returned word with the scoreboard's oldest queued word.
6. Report an error count of zero if all checks pass.
7. Write waveform data to `dump1.vcd`.

## Simulation

### Icarus Verilog

From the repository directory:

```powershell
iverilog -g2012 -s tb_async_fifo -o async_fifo_simv async_fifo.sv async_fifo_tb.sv
vvp async_fifo_simv
```

A successful run prints:

```text
TEST PASSED with 0 errors.
```

The simulator also creates `dump1.vcd`. Open it in GTKWave or another VCD
viewer to inspect the clocks, pointer movement, control flags, memory writes,
and read data.

![Testbench waveform](TB_Waveform.png)

## Repository Structure

| File | Description |
|---|---|
| `async_fifo.sv` | RTL implementation and top-level module |
| `async_fifo_tb.sv` | SystemVerilog testbench and scoreboard |
| `TB_Waveform.png` | Captured testbench waveform |
| `asynchronous-fifo-block-diagram.gif` | Design block diagram |

## Usage Example

```systemverilog
asynchronous_fifo #(
    .DEPTH(8),
    .DATA_WIDTH(8)
) u_fifo (
    .wclk(wclk),
    .wrst_n(wrst_n),
    .rclk(rclk),
    .rrst_n(rrst_n),
    .w_en(w_en),
    .r_en(r_en),
    .data_in(data_in),
    .full(full),
    .empty(empty),
    .data_out(data_out)
);
```
