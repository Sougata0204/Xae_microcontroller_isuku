# Development Guide

This document describes the CNN hardware extension integrated into the
Xae_microcontroller_isuku core and how it fits into the overall pipeline.

## Custom Opcode

A new opcode `OPCODE_CUSTOM_AI = 7'h7b` was added to the core package
(`xae_microcontroller_isuku_pkg.sv`). This occupies the RISC-V `CUSTOM-2`
opcode space reserved for implementation-specific extensions.

## CNN Acceleration Unit

The module `xae_cnn_unit.sv` implements three operations:

- **MAC (Multiply-Accumulate):** Computes `(A * B) + accumulator` in a single
  cycle using combinational logic.
- **ReLU:** Returns `max(0, A)` by checking the sign bit.
- **MaxPool:** Returns `max(A, B)` using signed comparison.

The operation is selected by the `funct3` field of the instruction:

| funct3 | Operation |
| :--- | :--- |
| `000` | CONV (MAC) |
| `001` | ReLU |
| `010` | MaxPool |

## Pipeline Integration

1. **Decoder** (`xae_microcontroller_isuku_decoder.sv`): Recognizes the custom
   opcode and asserts `ai_en_o` with the operation code from `funct3`.
2. **ID Stage** (`xae_microcontroller_isuku_id_stage.sv`): Forwards the enable
   and operator signals to the execution block.
3. **EX Block** (`xae_microcontroller_isuku_ex_block.sv`): Instantiates the CNN
   unit alongside the ALU and multiplier. The result multiplexer selects the CNN
   output when `ai_en_i` is asserted.

## Running the Testbench

```bash
iverilog -g2012 -o xae_cnn_test xae_cnn_unit_tb.sv xae_cnn_unit.sv
vvp xae_cnn_test
```

Expected output:

```
Starting CNN unit test...
Testing MAC Instruction...
Result:         50 (Expected: 50)
Testing ReLU Instruction (Negative input)...
Result:          0 (Expected: 0)
Testing ReLU Instruction (Positive input)...
Result:        100 (Expected: 100)
Testing MaxPool Instruction...
Result:        100 (Expected: 100)
CNN unit test completed.
```

## Assembly Usage

Custom instructions use R-type encoding with the `0x7B` opcode:

```
CONV  rd, rs1, rs2   # funct3 = 0x0, rd = (rs1 * rs2) + acc
RELU  rd, rs1        # funct3 = 0x1, rd = max(0, rs1)
MAXPOOL rd, rs1, rs2 # funct3 = 0x2, rd = max(rs1, rs2)
```
