### 📌 Key Features

* **Core Architecture:** Modular 32-bit RTL design structured under `AHB_TOP`, consisting of independent blocks: Pipelined Manager (`Manager`), Address Decoder (`Address_Decoder`), Response Multiplexer (`MUX`), and Default Subordinate (`Sub_Def`).
* **Pipelined Data Path & Alignment:** Implements a 2-phase Address/Data pipeline with Little-Endian byte-lane alignment (`BYTE`, `HALFWORD`, `WORD`) across both read and write paths.
* **Burst & Transfer Control:** Supports all 8 AHB-Lite burst types (`SINGLE`, `INCR`, `WRAP4/8/16`, `INCR4/8/16`), `BUSY` transfer insertion without address duplication, and seamless Wait State (`HREADY`) stalling.
* **Memory Mapping & 2-Cycle Error Handling:** Decodes 64 KB regions per Subordinate (`HSEL_1`–`HSEL_3`) and routes unmapped addresses to a Moore-FSM `Sub_Def`, generating compliant 2-cycle `ERROR` responses with automatic burst abort.
* **Verification:** Provides self-checking SystemVerilog unit (`TB_Manager.sv`) and system-level (`AHB_TOP_TB.sv`) testbenches running on Questa/ModelSim, utilizing behavioral 256-byte RAM BFMs with configurable Wait States.

### 📂 Directory Structure

* `SRC/` : Contains SystemVerilog RTL source code (`AHB_TOP.sv`, `Manager.sv`, `Address_Decoder.sv`, `MUX.sv`, `Sub_Def.sv`) and the Testbench environment (`TB_Manager.sv`, `AHB_TOP_TB.sv`).
* `REPORT/` : Contains detailed project documentation, architectural block diagrams, and waveform results.

### 📖 Documentation

Detailed technical specifications, micro-architectural diagrams, and simulation verification reports are available in the `REPORT/` directory.

# PROJECT AMBA 3 AHB-LITE

* AHB_TOP module block

<!-- Drag and drop your AHB_TOP block diagram image into the line below to replace the link -->
<img width="1436" height="806" alt="Screenshot 2026-12-31 150441" src="https://github.com/user-attachments/assets/92d85bc3-4872-4f23-9c95-5b87ebea983f" />


---

I/O Signal List by Module

## Table of Contents

* [AHB_TOP](#ahb_top)
* [Manager](#manager)
* [Address_Decoder](#address_decoder)
* [MUX](#mux)
* [Sub_Def](#sub_def)

---

### AHB_TOP

File: `AHB_TOP.sv`

| Signal | Direction | Type/Width | Description |
| :--- | :--- | :--- | :--- |
| HCLK | input | logic | System clock |
| HRESETn | input | logic | Active-low asynchronous reset |
| req_valid | input | logic | Request valid from Core |
| req_busy | input | logic | Insert BUSY cycle during burst |
| burst_cont | input | logic | Continue undefined-length INCR burst |
| req_ready | output | logic | Manager ready to accept new request |
| req_addr | input | logic [31:0] | Base transfer address from Core |
| req_write | input | logic | Transfer direction (1: Write, 0: Read) |
| req_size | input | logic [2:0] | Transfer size (BYTE, HALFWORD, WORD) |
| req_burst | input | logic [2:0] | Burst type (8 AHB-Lite burst modes) |
| req_wdata | input | logic [31:0] | Right-aligned write data from Core |
| req_wdata_ready | output | logic | Handshake indicating write data latched |
| resp_rdata | output | logic [31:0] | Right-aligned read data to Core |
| resp_valid | output | logic | Data phase completion valid flag |
| resp_err | output | logic | Transfer error response flag |
| resp_last | output | logic | Last beat or early error abort flag |
| HADDR | output | logic [31:0] | 32-bit AHB address bus to Subordinates |
| HTRANS | output | logic [1:0] | Transfer type (IDLE, BUSY, NONSEQ, SEQ) |
| HWRITE | output | logic | Transfer direction to Subordinates |
| HSIZE | output | logic [2:0] | Transfer size to Subordinates |
| HBURST | output | logic [2:0] | Burst type to Subordinates |
| HWDATA | output | logic [31:0] | Little-Endian aligned write data bus |
| HREADY | output | logic | Global transfer ready signal (HREADYIN) |
| HSEL_1 | output | logic | Select signal for Subordinate 1 |
| HSEL_2 | output | logic | Select signal for Subordinate 2 |
| HSEL_3 | output | logic | Select signal for Subordinate 3 |
| HRDATA_1 | input | logic [31:0] | Read data bus from Subordinate 1 |
| HRDATA_2 | input | logic [31:0] | Read data bus from Subordinate 2 |
| HRDATA_3 | input | logic [31:0] | Read data bus from Subordinate 3 |
| HRESP_1 | input | logic | Response status from Subordinate 1 |
| HRESP_2 | input | logic | Response status from Subordinate 2 |
| HRESP_3 | input | logic | Response status from Subordinate 3 |
| HREADYOUT_1 | input | logic | Ready output from Subordinate 1 |
| HREADYOUT_2 | input | logic | Ready output from Subordinate 2 |
| HREADYOUT_3 | input | logic | Ready output from Subordinate 3 |

<br>

### Manager

File: `Manager.sv`

| Signal | Direction | Type/Width | Description |
| :--- | :--- | :--- | :--- |
| HCLK | input | logic | System clock |
| HRESETn | input | logic | Active-low asynchronous reset |
| req_valid | input | logic | Request valid from Core |
| req_busy | input | logic | Insert BUSY transfer cycle |
| burst_cont | input | logic | Continue undefined-length INCR burst |
| req_ready | output | logic | Ready to accept a new Core command |
| req_addr | input | logic [31:0] | Base transfer address from Core |
| req_write | input | logic | Transfer direction (1: Write, 0: Read) |
| req_size | input | logic [2:0] | Transfer size (BYTE, HALFWORD, WORD) |
| req_burst | input | logic [2:0] | Burst mode encoding |
| req_wdata | input | logic [31:0] | Right-aligned write data from Core |
| req_wdata_ready | output | logic | Write data capture handshake |
| resp_rdata | output | logic [31:0] | Extracted, zero-extended read data |
| resp_valid | output | logic | Valid response on Data Phase completion |
| resp_err | output | logic | Asserted on ERROR response (Cycle 2) |
| resp_last | output | logic | Asserted on final beat or error abort |
| HTRANS | output | logic [1:0] | AHB transfer type |
| HADDR | output | logic [31:0] | 32-bit AHB address bus |
| HSIZE | output | logic [2:0] | AHB transfer size |
| HWRITE | output | logic | AHB write/read control |
| HBURST | output | logic [2:0] | AHB burst type |
| HWDATA | output | logic [31:0] | Byte-lane aligned AHB write data |
| HRDATA | input | logic [31:0] | AHB read data from MUX |
| HREADY | input | logic | Global ready signal from MUX |
| HRESP | input | logic | Transfer response from MUX (0: OKAY, 1: ERROR) |

<br>

### Address_Decoder

File: `Address_Decoder.sv`

| Signal | Direction | Type/Width | Description |
| :--- | :--- | :--- | :--- |
| HADDR | input | logic [31:0] | 32-bit AHB address (decodes upper 16 bits `[31:16]`) |
| HSEL_1 | output | logic | Subordinate 1 select (`0x0000_0000`–`0x0000_FFFF`) |
| HSEL_2 | output | logic | Subordinate 2 select (`0x0001_0000`–`0x0001_FFFF`) |
| HSEL_3 | output | logic | Subordinate 3 select (`0x0002_0000`–`0x0002_FFFF`) |
| HSEL_DEF | output | logic | Default Subordinate select (`0x0003_0000`–`0xFFFF_FFFF`) |
| mux_sel | output | logic [1:0] | Encoded 2-bit select for Response MUX |

<br>

### MUX

File: `MUX.sv`

| Signal | Direction | Type/Width | Description |
| :--- | :--- | :--- | :--- |
| HCLK | input | logic | System clock |
| HRESETn | input | logic | Active-low reset (initializes select to `2'b11`) |
| mux_sel | input | logic [1:0] | Address-phase select from Address_Decoder |
| HRDATA_1 | input | logic [31:0] | Read data from Subordinate 1 |
| HRDATA_2 | input | logic [31:0] | Read data from Subordinate 2 |
| HRDATA_3 | input | logic [31:0] | Read data from Subordinate 3 |
| HRDATA_DEF | input | logic [31:0] | Read data from Default Subordinate |
| HRESP_1 | input | logic | Response from Subordinate 1 |
| HRESP_2 | input | logic | Response from Subordinate 2 |
| HRESP_3 | input | logic | Response from Subordinate 3 |
| HRESP_DEF | input | logic | Response from Default Subordinate |
| HREADYOUT_1 | input | logic | Ready output from Subordinate 1 |
| HREADYOUT_2 | input | logic | Ready output from Subordinate 2 |
| HREADYOUT_3 | input | logic | Ready output from Subordinate 3 |
| HREADYOUT_DEF | input | logic | Ready output from Default Subordinate |
| HRDATA | output | logic [31:0] | Multiplexed read data to Manager |
| HRESP | output | logic | Multiplexed response to Manager |
| HREADY | output | logic | Multiplexed global ready signal (also gates select DFF) |

<br>

### Sub_Def

File: `Sub_Def.sv`

| Signal | Direction | Type/Width | Description |
| :--- | :--- | :--- | :--- |
| HCLK | input | logic | System clock |
| HRESETn | input | logic | Active-low reset (resets Moore FSM to `OKAY`) |
| HSEL_DEF | input | logic | Default Subordinate select from Address_Decoder |
| HTRANS | input | logic [1:0] | Transfer type (uses `HTRANS[1]` to detect valid access) |
| HREADYIN | input | logic | Global HREADY feedback input |
| HREADYOUT_DEF | output | logic | Ready output (`0` in `ERR1`, `1` in `OKAY`/`ERR2`) |
| HRESP_DEF | output | logic | Response output (`0` in `OKAY`, `1` in `ERR1`/`ERR2`) |
| HRDATA_DEF | output | logic [31:0] | Read data output (tied to `32'd0`) |

