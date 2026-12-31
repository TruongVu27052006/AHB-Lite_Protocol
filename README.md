### 📌 Key Features

* **Core Architecture:** Modular 32-bit RTL design structured under `Top_AHB`, consisting of independent blocks: Pipelined Manager (`Manager`), Address Decoder (`Address_Decoder`), Response Multiplexer (`MUX`), and Default Subordinate (`Sub_Def`).
* **Pipelined Data Path & Alignment:** Implements a 2-phase Address/Data pipeline with Little-Endian byte-lane alignment (`BYTE`, `HALFWORD`, `WORD`) across both read and write paths.
* **Burst & Transfer Control:** Supports all 8 AHB-Lite burst types (`SINGLE`, `INCR`, `WRAP4/8/16`, `INCR4/8/16`), `BUSY` transfer insertion without address duplication, and seamless Wait State (`HREADY`) stalling.
* **Memory Mapping & 2-Cycle Error Handling:** Decodes 64 KB regions per Subordinate (`HSEL_1`–`HSEL_3`) and routes unmapped addresses to a Moore-FSM `Sub_Def`, generating compliant 2-cycle `ERROR` responses with automatic burst abort.
* **Verification:** Provides self-checking SystemVerilog unit (`TB_Manager.sv`) and system-level (`AHB_TOP_TB.sv`) testbenches running on Questa/ModelSim, utilizing behavioral 256-byte RAM BFMs with configurable Wait States.

### 📂 Directory Structure

* `SRC/` : Contains SystemVerilog RTL source code (`Top_AHB.sv`, `Manager.sv`, `Address_Decoder.sv`, `MUX.sv`, `Sub_Def.sv`) and the Testbench environment (`TB_Manager.sv`, `AHB_TOP_TB.sv`).
* `REPORT/` : Contains detailed project documentation, architectural block diagrams, and waveform results.

### 📖 Documentation

Detailed technical specifications, micro-architectural diagrams, and simulation verification reports are available in the `REPORT/` directory.
