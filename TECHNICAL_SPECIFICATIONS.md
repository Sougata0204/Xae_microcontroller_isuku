# Xae_microcontroller_isuku Technical Specifications

## 1. Architecture Overview

Xae_microcontroller_isuku is a 32-bit RISC-V core with a 2-stage pipeline
(IF/ID + EX/WB). The execution stage hosts the main ALU, an optional
multiplier/divider, a CNN acceleration unit, and a Titan NPU bridge.

### 1.1 Instruction Format

The CNN instructions use R-type encoding:

- **Opcode:** `0111101` (`0x7B`, CUSTOM-2 space)
- **funct3:** Selects the operation
- **Latency:** 1 clock cycle (fully combinational)

## 2. CNN Unit Operations

| Operation | funct3 | Description |
| :--- | :--- | :--- |
| CONV (MAC) | `000` | `result = (A * B) + accumulator` |
| ReLU | `001` | `result = (A >= 0) ? A : 0` |
| MaxPool | `010` | `result = (A > B) ? A : B` (signed) |

## 3. Performance Estimates

Cycle counts compared to equivalent software loops:

| Task | Software (cycles) | Hardware (cycles) | Speedup |
| :--- | :--- | :--- | :--- |
| Single MAC | 45 | 1 | 45x |
| ReLU | 12 | 1 | 12x |
| Max Pooling | 10 | 1 | 10x |



## 5. Resource Utilization

- 32x32-bit single-cycle signed multiplier (shared with MAC path)
- Zero-latency output muxing into the main result bus
