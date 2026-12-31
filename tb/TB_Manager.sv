`timescale 1ns/1ps

module TB_Manager;

    // -------------------------------------------------------------------------
    // 1. Tin hieu ket noi DUT
    // -------------------------------------------------------------------------
    logic        HCLK;
    logic        HRESETn;

    logic        req_valid;
    logic        req_busy;
    logic        burst_cont;
    logic        req_ready;
    logic [31:0] req_addr;
    logic        req_write;
    logic [2:0]  req_size;
    logic [2:0]  req_burst;

    logic [31:0] req_wdata;
    logic        req_wdata_ready;

    logic [31:0] resp_rdata;
    logic        resp_valid;
    logic        resp_err;
    logic        resp_last;

    logic [1:0]  HTRANS;
    logic [31:0] HADDR;
    logic [2:0]  HSIZE;
    logic        HWRITE;
    logic [2:0]  HBURST;
    logic [31:0] HWDATA;

    logic [31:0] HRDATA;
    logic        HREADY;
    logic        HRESP;

    // Hang so kich thuoc & burst
    localparam logic [2:0] SIZE_BYTE  = 3'b000;
    localparam logic [2:0] SIZE_HALF  = 3'b001;
    localparam logic [2:0] SIZE_WORD  = 3'b010;
    localparam logic [2:0] BURST_SGL  = 3'b000;
    localparam logic [2:0] BURST_INC4 = 3'b011;

    int          err_cnt;
    logic [31:0] wbuf [0:3];

    // -------------------------------------------------------------------------
    // 2. Khoi tao DUT (Manager)
    // -------------------------------------------------------------------------
    Manager dut (.*);

    // Tao xung clock 100 MHz (chu ky 10ns)
    initial HCLK = 1'b0;
    always #5 HCLK = ~HCLK;

    // -------------------------------------------------------------------------
    // 3. Behavioral Slave gia lap (RAM 256 byte + ERROR 2 chu ky neu addr >= 0x100)
    // -------------------------------------------------------------------------
    logic [7:0]  mem [0:255];
    logic        s_valid;   // Giao dich co that hay khong 
    logic        s_write;
    logic [31:0] s_addr;
    logic [2:0]  s_size;
    logic [1:0]  s_err_st; // 00: OKAY, 01: ERR Chu ky 1, 10: ERR Chu ky 2

    always_ff @(posedge HCLK or negedge HRESETn) begin
        if (!HRESETn) begin
            s_valid  <= 1'b0;
            s_write  <= 1'b0;
            s_addr   <= 32'd0;
            s_size   <= 3'd0;
            s_err_st <= 2'b00;
            for (int i = 0; i < 256; i++) begin
                mem[i] <= 8'h00;
            end
        end else begin
            // A. Xu ly Data Phase (Ghi vao RAM khi giao dich OKAY)
            if (s_valid && s_write && HREADY && !HRESP) begin
                case (s_size)
                    SIZE_BYTE: begin
                        case (s_addr[1:0])
                            2'b00: mem[s_addr[7:0]] <= HWDATA[7:0];
                            2'b01: mem[s_addr[7:0]] <= HWDATA[15:8];
                            2'b10: mem[s_addr[7:0]] <= HWDATA[23:16];
                            2'b11: mem[s_addr[7:0]] <= HWDATA[31:24];
                        endcase
                    end
                    SIZE_HALF: begin
                        if (s_addr[1] == 1'b0) begin
                            mem[{s_addr[7:2], 2'b00}] <= HWDATA[7:0];
                            mem[{s_addr[7:2], 2'b01}] <= HWDATA[15:8];
                        end else begin
                            mem[{s_addr[7:2], 2'b10}] <= HWDATA[23:16];
                            mem[{s_addr[7:2], 2'b11}] <= HWDATA[31:24];
                        end
                    end
                    SIZE_WORD: begin
                        mem[{s_addr[7:2], 2'b00}] <= HWDATA[7:0];
                        mem[{s_addr[7:2], 2'b01}] <= HWDATA[15:8];
                        mem[{s_addr[7:2], 2'b10}] <= HWDATA[23:16];
                        mem[{s_addr[7:2], 2'b11}] <= HWDATA[31:24];
                    end
                    default: ;
                endcase
            end

            // B. Cap nhat FSM phan hoi ERROR 2 chu ky & chot Address Phase moi
            if (s_err_st == 2'b01) begin
                s_err_st <= 2'b10; // Sang Chu ky 2 cua ERROR (HREADY=1, HRESP=1)
            end else if (HREADY) begin
                s_valid <= HTRANS[1];
                s_write <= HWRITE;
                s_addr  <= HADDR;
                s_size  <= HSIZE;
                if (HTRANS[1] && (HADDR >= 32'h0000_0100))
                    s_err_st <= 2'b01; // Vao Chu ky 1 cua ERROR (HREADY=0, HRESP=1)
                else
                    s_err_st <= 2'b00;
            end
        end
    end

    // Ngo ra to hop cua Slave
    assign HREADY = (s_err_st != 2'b01);
    assign HRESP  = (s_err_st != 2'b00);

    always_comb begin
        if (s_valid && !s_write && (s_err_st == 2'b00)) begin
            HRDATA = {mem[{s_addr[7:2], 2'b11}],
                      mem[{s_addr[7:2], 2'b10}],
                      mem[{s_addr[7:2], 2'b01}],
                      mem[{s_addr[7:2], 2'b00}]};
        end else begin
            HRDATA = 32'd0;
        end
    end

    // -------------------------------------------------------------------------
    // 4. Cac Task ho tro gui lenh (Lai o negedge, lay mau o posedge tranh race)
    // -------------------------------------------------------------------------
    task automatic do_single_write(
        input logic [31:0] addr,
        input logic [31:0] data,
        input logic [2:0]  size
    );
        @(negedge HCLK);
        wait (req_ready == 1'b1);
        req_valid = 1'b1;
        req_addr  = addr;
        req_write = 1'b1;
        req_size  = size;
        req_burst = BURST_SGL;
        req_wdata = data;

        @(negedge HCLK);
        req_valid = 1'b0;

        // Cho phan hoi ket thuc
        do @(posedge HCLK); while (!resp_valid);
        if (resp_err || !resp_last) begin
            $display("[FAIL] Single Write addr=0x%08h: err=%0b last=%0b", addr, resp_err, resp_last);
            err_cnt++;
        end
    endtask

    task automatic do_single_read(
        input logic [31:0] addr,
        input logic [2:0]  size,
        input logic [31:0] exp_data
    );
        @(negedge HCLK);
        wait (req_ready == 1'b1);
        req_valid = 1'b1;
        req_addr  = addr;
        req_write = 1'b0;
        req_size  = size;
        req_burst = BURST_SGL;

        @(negedge HCLK);
        req_valid = 1'b0;

        do @(posedge HCLK); while (!resp_valid);
        if (resp_err || !resp_last || (resp_rdata !== exp_data)) begin
            $display("[FAIL] Single Read addr=0x%08h: got=0x%08h exp=0x%08h err=%0b last=%0b",
                     addr, resp_rdata, exp_data, resp_err, resp_last);
            err_cnt++;
        end else begin
            $display("[PASS] Single Read addr=0x%08h data=0x%08h", addr, resp_rdata);
        end
    endtask

    // -------------------------------------------------------------------------
    // 5. Kich ban Sanity Test chinh
    // -------------------------------------------------------------------------
    initial begin
        err_cnt    = 0;
        HRESETn    = 1'b0;
        req_valid  = 1'b0;
        req_busy   = 1'b0;
        burst_cont = 1'b0;
        req_addr   = 32'd0;
        req_write  = 1'b0;
        req_size   = SIZE_WORD;
        req_burst  = BURST_SGL;
        req_wdata  = 32'd0;

        wbuf[0] = 32'hA000_0001;
        wbuf[1] = 32'hA000_0002;
        wbuf[2] = 32'hA000_0003;
        wbuf[3] = 32'hA000_0004;

        // --- TEST 1: Reset ---
        repeat (3) @(posedge HCLK);
        if (HTRANS !== 2'b00 || resp_valid !== 1'b0) begin
            $display("[FAIL] Reset state sai: HTRANS=%b resp_valid=%b", HTRANS, resp_valid);
            err_cnt++;
        end
        @(negedge HCLK) HRESETn = 1'b1;
        $display("[PASS] Test 1: Reset sach");

        // --- TEST 2: Single Write & Read (WORD, BYTE lane 1, HALFWORD lane cao) ---
        do_single_write(32'h0000_0000, 32'h1122_3344, SIZE_WORD);
        do_single_read (32'h0000_0000, SIZE_WORD, 32'h1122_3344);

        // Ghi de byte lane 1 (addr 0x01) = 0xAA -> word thanh 0x1122_AA44
        do_single_write(32'h0000_0001, 32'h0000_00AA, SIZE_BYTE);
        do_single_read (32'h0000_0001, SIZE_BYTE, 32'h0000_00AA);

        // Ghi de halfword cao (addr 0x02) = 0xBEEF -> word thanh 0xBEEF_AA44
        do_single_write(32'h0000_0002, 32'h0000_BEEF, SIZE_HALF);
        do_single_read (32'h0000_0000, SIZE_WORD, 32'hBEEF_AA44);
        $display("[PASS] Test 2: Single R/W & Little-Endian Byte Lane");

        // --- TEST 3: Burst INCR4 Write & Read ---
        @(negedge HCLK);
        wait (req_ready == 1'b1);
        req_valid = 1'b1;
        req_addr  = 32'h0000_0010;
        req_write = 1'b1;
        req_size  = SIZE_WORD;
        req_burst = BURST_INC4;
        req_wdata = wbuf[0];

        @(negedge HCLK);
        req_valid = 1'b0;

        fork
            // Luong cap du lieu ghi theo req_wdata_ready
            begin
                for (int i = 0; i < 4; i++) begin
                    do @(posedge HCLK); while (!req_wdata_ready);
                    @(negedge HCLK);
                    if (i < 3) req_wdata = wbuf[i + 1];
                end
            end
            // Luong cho du 4 phan hoi ghi
            begin
                for (int j = 0; j < 4; j++) begin
                    do @(posedge HCLK); while (!resp_valid);
                    if (resp_err || (resp_last !== (j == 3))) begin
                        $display("[FAIL] INCR4 Write beat %0d: err=%0b last=%0b", j, resp_err, resp_last);
                        err_cnt++;
                    end
                end
            end
        join

        // Phat INCR4 Read tai 0x10..0x1C de doi chieu
        @(negedge HCLK);
        wait (req_ready == 1'b1);
        req_valid = 1'b1;
        req_addr  = 32'h0000_0010;
        req_write = 1'b0;
        req_size  = SIZE_WORD;
        req_burst = BURST_INC4;

        @(negedge HCLK);
        req_valid = 1'b0;

        for (int r_idx = 0; r_idx < 4; r_idx++) begin
            do @(posedge HCLK); while (!resp_valid);
            if (resp_err || (resp_rdata !== wbuf[r_idx]) || (resp_last !== (r_idx == 3))) begin
                $display("[FAIL] INCR4 Read beat %0d: got=0x%08h exp=0x%08h last=%0b",
                         r_idx, resp_rdata, wbuf[r_idx], resp_last);
                err_cnt++;
            end
        end
        $display("[PASS] Test 3: Burst INCR4 Write & Read");

        // --- TEST 4: Kiem tra ERROR 2 chu ky & huy Burst (addr = 0x100) ---
        @(negedge HCLK);
        wait (req_ready == 1'b1);
        req_valid = 1'b1;
        req_addr  = 32'h0000_0100;  // Dia chi ngoai vung nho 
        req_write = 1'b0;
        req_size  = SIZE_WORD;
        req_burst = BURST_INC4;

        @(negedge HCLK);
        req_valid = 1'b0;

        do @(posedge HCLK); while (!resp_valid);
        if (!resp_err || !resp_last || HTRANS !== 2'b00) begin
            $display("[FAIL] Test 4 ERROR abort: err=%0b last=%0b HTRANS=%b", resp_err, resp_last, HTRANS);
            err_cnt++;
        end else begin
            $display("[PASS] Test 4: ERROR 2 chu ky & huy Burst ve IDLE");
        end

        // Tong ket
        repeat (3) @(posedge HCLK);
        if (err_cnt == 0)
            $display("\n=== SANITY TEST PASSED (0 ERRORS) ===");
        else
            $display("\n=== SANITY TEST FAILED (%0d ERRORS) ===", err_cnt);
        $finish;
    end

        

endmodule

