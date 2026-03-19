# Xae_microcontroller_isuku

[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](https://opensource.org/licenses/MIT)

Xae_microcontroller_isuku is a 32-bit RISC-V CPU core written in SystemVerilog,
targeting embedded control applications with optional hardware-accelerated
CNN inference. The design is based on a 2-stage pipeline and supports the
RV32IMC instruction set with optional Bit Manipulation (B) extensions.

## Features

- RV32I / RV32E base ISA
- M extension (hardware multiply/divide, configurable latency)
- C extension (compressed instructions, including Zca/Zcb/Zcmp subsets)
- B extension (bit manipulation, multiple configurations)
- Custom CNN acceleration unit (`CONV`, `ReLU`, `MaxPool` via opcode `0x7B`)
- Titan NPU bridge for external accelerator dispatch
- Configurable PMP (up to 16 regions)
- Optional instruction cache with ECC
- Optional branch predictor and branch target ALU
- Lockstep configuration for safety-critical applications

## Configurations

| Config | Features | CoreMark/MHz | Area (kGE) |
| :--- | :--- | :--- | :--- |
| `micro` | RV32EC | 0.904 | 16.85 |
| `small` | RV32IMC, 3-cycle mult | 2.47 | 26.60 |
| `maxperf` | RV32IMC, 1-cycle mult, BT ALU | 3.13 | 32.48 |
| `maxperf-pmp-bmfull` | RV32IMCB, 1-cycle mult, BT ALU, 16 PMP | 3.13 | 66.02 |

## Directory Structure

```
xae_microcontroller_isuku_pkg.sv    Core package (types, constants, opcodes)
xae_microcontroller_isuku_core.sv   Top-level core module
xae_microcontroller_isuku_if_stage.sv   Instruction fetch stage
xae_microcontroller_isuku_id_stage.sv   Instruction decode stage
xae_microcontroller_isuku_ex_block.sv   Execution block (ALU, mult/div, CNN, Titan)
xae_microcontroller_isuku_decoder.sv    Instruction decoder
xae_cnn_unit.sv                     CNN acceleration unit
xae_microcontroller_isuku_titan_bridge.sv   Titan NPU bridge
xae_cnn_unit_tb.sv                  CNN unit testbench
xae_unified_tb.sv                   Combined CNN + Titan testbench
xae_torture_suite_tb.sv             Stress/regression test suite
syn/                                Synthesis scripts and logs
```

## Building and Simulation

The RTL can be simulated with Icarus Verilog:

```bash
# CNN unit standalone test
iverilog -g2012 -o xae_cnn_test xae_cnn_unit_tb.sv xae_cnn_unit.sv
vvp xae_cnn_test

# Unified architecture test
iverilog -g2012 -o xae_unified_test xae_unified_tb.sv \
    xae_cnn_unit.sv xae_microcontroller_isuku_titan_bridge.sv
vvp xae_unified_test

# Torture suite
iverilog -g2012 -o xae_torture_test xae_torture_suite_tb.sv \
    xae_cnn_unit.sv xae_microcontroller_isuku_titan_bridge.sv
vvp xae_torture_test
```



## CNN Extension

The custom CNN unit provides single-cycle hardware acceleration for common
neural network operations. Instructions use the `CUSTOM-2` opcode space
(`0x7B`) with the operation selected via `funct3`:

| Operation | funct3 | Description |
| :--- | :--- | :--- |
| CONV (MAC) | `000` | `rd = (rs1 * rs2) + accumulator` |
| ReLU | `001` | `rd = max(0, rs1)` |
| MaxPool | `010` | `rd = max(rs1, rs2)` |

## Contributing

Contributions are welcome. Please follow the
[lowRISC Verilog Coding Style Guide](https://github.com/lowRISC/style-guides/blob/master/VerilogCodingStyle.md)
and split large changes into focused commits.

## License

MIT License. See [LICENSE](LICENSE) for details.
