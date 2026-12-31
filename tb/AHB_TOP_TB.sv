`timescale 1ns/1ps

//==============================================================================
// 1. SUBORDINATE BFM (RAM 256-byte Little-Endian + Wait State tuy chinh)
//==============================================================================
module ahb_sub_bfm #(
    parameter int          WAIT_CYCLES = 0,
    parameter logic [7:0]  INIT_VAL    = 8'h00
)(
    input  logic        HCLK,
    input  logic        HRESETn,
    input  logic        HSEL,
    input  logic [31:0] HADDR,
    input  logic [1:0]  HTRANS,
    input  logic        HWRITE,
    input  logic [2:0]  HSIZE,
    input  logic [31:0] HWDATA,
    input  logic        HREADYIN,
    output logic [31:0] HRDATA,
    output logic        HRESP,
    output logic        HREADYOUT
);
    localparam logic [2:0] SIZE_BYTE = 3'b000;
    localparam logic [2:0] SIZE_HALF = 3'b001;
    localparam logic [2:0] SIZE_WORD = 3'b010;

    logic [7:0]  mem [0:255];
    logic        s_valid;
    logic        s_write;
    logic [31:0] s_addr;
    logic [2:0]  s_size;
    int          wait_cnt;

    // Ngo ra dang Moore (chi phu thuoc thanh ghi -> khong dinh Comb Loop)
    assign HREADYOUT = (s_valid && (wait_cnt > 0)) ? 1'b0 : 1'b1;
    assign HRESP     = 1'b0; // OKAY

    always_comb begin
        if (s_valid && !s_write) begin
            HRDATA = {mem[{s_addr[7:2], 2'b11}],
                      mem[{s_addr[7:2], 2'b10}],
                      mem[{s_addr[7:2], 2'b01}],
                      mem[{s_addr[7:2], 2'b00}]};
        end else begin
            HRDATA = 32'd0;
        end
    end

    always_ff @(posedge HCLK or negedge HRESETn) begin
        if (!HRESETn) begin
            s_valid  <= 1'b0;
            s_write  <= 1'b0;
            s_addr   <= 32'd0;
            s_size   <= 3'd0;
            wait_cnt <= 0;
            for (int i = 0; i < 256; i++) begin
                mem[i] <= INIT_VAL;
            end
        end else begin
            // A. Thuc thi Pha Du lieu (Ghi vao RAM khi het Wait State)
            if (s_valid && s_write && (wait_cnt == 0) && HREADYIN) begin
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

            // B. Dem Wait State hoac chot Pha Dia chi moi khi HREADYIN = 1
            if (s_valid && (wait_cnt > 0)) begin
                wait_cnt <= wait_cnt - 1;
            end else if (HREADYIN) begin
                if (HSEL && HTRANS[1]) begin
                    s_valid  <= 1'b1;
                    s_write  <= HWRITE;
                    s_addr   <= HADDR;
                    s_size   <= HSIZE;
                    wait_cnt <= WAIT_CYCLES;
                end else begin
                    s_valid  <= 1'b0;
                    wait_cnt <= 0;
                end
            end
        end
    end
endmodule

//==============================================================================
// 2. DIRECTED TESTBENCH CHO TOP_AHB
//==============================================================================
module tb_Top_AHB;

    // Tin hieu he thong
    logic        HCLK;
    logic        HRESETn;

    // Core <-> Top_AHB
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

    // Top_AHB <-> 3 Subordinate BFM
    logic [31:0] HADDR;
    logic [1:0]  HTRANS;
    logic        HWRITE;
    logic [2:0]  HSIZE;
    logic [2:0]  HBURST;
    logic [31:0] HWDATA;
    logic        HREADY;

    logic        HSEL_1, HSEL_2, HSEL_3;
    logic [31:0] HRDATA_1, HRDATA_2, HRDATA_3;
    logic        HRESP_1, HRESP_2, HRESP_3;
    logic        HREADYOUT_1, HREADYOUT_2, HREADYOUT_3;

    // Hang so giao thuc
    localparam logic [2:0] SIZE_BYTE    = 3'b000;
    localparam logic [2:0] SIZE_HALF    = 3'b001;
    localparam logic [2:0] SIZE_WORD    = 3'b010;

    localparam logic [2:0] BURST_SINGLE = 3'b000;
    localparam logic [2:0] BURST_INCR   = 3'b001;
    localparam logic [2:0] BURST_WRAP4  = 3'b010;
    localparam logic [2:0] BURST_INCR4  = 3'b011;

    int          err_cnt;
    int          err_before;
    logic [31:0] wbuf [0:3];

    //==========================================================================
    // Khoi tao DUT (Top_AHB)
    //==========================================================================
    Top_AHB u_dut (
        .HCLK            (HCLK),
        .HRESETn         (HRESETn),
        .req_valid       (req_valid),
        .req_busy        (req_busy),
        .burst_cont      (burst_cont),
        .req_ready       (req_ready),
        .req_addr        (req_addr),
        .req_write       (req_write),
        .req_size        (req_size),
        .req_burst       (req_burst),
        .req_wdata       (req_wdata),
        .req_wdata_ready (req_wdata_ready),
        .resp_rdata      (resp_rdata),
        .resp_valid      (resp_valid),
        .resp_err        (resp_err),
        .resp_last       (resp_last),

        .HADDR           (HADDR),
        .HTRANS          (HTRANS),
        .HWRITE          (HWRITE),
        .HSIZE           (HSIZE),
        .HBURST          (HBURST),
        .HWDATA          (HWDATA),
        .HREADY          (HREADY),

        .HSEL_1          (HSEL_1),
        .HSEL_2          (HSEL_2),
        .HSEL_3          (HSEL_3),

        .HRDATA_1        (HRDATA_1),
        .HRESP_1         (HRESP_1),
        .HREADYOUT_1     (HREADYOUT_1),

        .HRDATA_2        (HRDATA_2),
        .HRESP_2         (HRESP_2),
        .HREADYOUT_2     (HREADYOUT_2),

        .HRDATA_3        (HRDATA_3),
        .HRESP_3         (HRESP_3),
        .HREADYOUT_3     (HREADYOUT_3)
    );

    //==========================================================================
    // 3 Subordinate ao (BFM) noi ngoai Top_AHB
    //==========================================================================
    // Sub 1: 0x0000_xxxx (0 Wait State)
    ahb_sub_bfm #(.WAIT_CYCLES(0), .INIT_VAL(8'h11)) u_sub1 (
        .HCLK(HCLK), .HRESETn(HRESETn), .HSEL(HSEL_1),
        .HADDR(HADDR), .HTRANS(HTRANS), .HWRITE(HWRITE), .HSIZE(HSIZE),
        .HWDATA(HWDATA), .HREADYIN(HREADY),
        .HRDATA(HRDATA_1), .HRESP(HRESP_1), .HREADYOUT(HREADYOUT_1)
    );

    // Sub 2: 0x0001_xxxx (2 Wait States)
    ahb_sub_bfm #(.WAIT_CYCLES(2), .INIT_VAL(8'h22)) u_sub2 (
        .HCLK(HCLK), .HRESETn(HRESETn), .HSEL(HSEL_2),
        .HADDR(HADDR), .HTRANS(HTRANS), .HWRITE(HWRITE), .HSIZE(HSIZE),
        .HWDATA(HWDATA), .HREADYIN(HREADY),
        .HRDATA(HRDATA_2), .HRESP(HRESP_2), .HREADYOUT(HREADYOUT_2)
    );

    // Sub 3: 0x0002_xxxx (1 Wait State)
    ahb_sub_bfm #(.WAIT_CYCLES(1), .INIT_VAL(8'h33)) u_sub3 (
        .HCLK(HCLK), .HRESETn(HRESETn), .HSEL(HSEL_3),
        .HADDR(HADDR), .HTRANS(HTRANS), .HWRITE(HWRITE), .HSIZE(HSIZE),
        .HWDATA(HWDATA), .HREADYIN(HREADY),
        .HRDATA(HRDATA_3), .HRESP(HRESP_3), .HREADYOUT(HREADYOUT_3)
    );

    // Tao xung Clock 100 MHz (chu ky 10ns)
    initial HCLK = 1'b0;
    always #5 HCLK = ~HCLK;

    // Watchdog chong treo mo phong
    initial begin
        #50000;
        $display("\n[TIMEOUT] Mo phong bi treo qua 50000ns!");
        $finish;
    end

    //==========================================================================
    // 3. CAC TASK HO TRO (Da sua loi timing wait(req_ready))
    //==========================================================================
    task automatic do_single_write(
        input logic [31:0] addr,
        input logic [31:0] data,
        input logic [2:0]  size,
        input logic        exp_err,
        input string       tag
    );
        @(negedge HCLK);
        while (!req_ready) @(negedge HCLK);
        req_valid = 1'b1;
        req_addr  = addr;
        req_write = 1'b1;
        req_size  = size;
        req_burst = BURST_SINGLE;
        req_wdata = data;

        @(negedge HCLK);
        req_valid = 1'b0;

        do @(posedge HCLK); while (!resp_valid);
        if ((resp_err !== exp_err) || !resp_last) begin
            $display("[FAIL] %s | WR addr=0x%08h err=%0b (exp %0b) last=%0b",
                     tag, addr, resp_err, exp_err, resp_last);
            err_cnt++;
        end
    endtask

    task automatic do_single_read(
        input logic [31:0] addr,
        input logic [2:0]  size,
        input logic [31:0] exp_data,
        input logic        exp_err,
        input string       tag
    );
        @(negedge HCLK);
        while (!req_ready) @(negedge HCLK);
        req_valid = 1'b1;
        req_addr  = addr;
        req_write = 1'b0;
        req_size  = size;
        req_burst = BURST_SINGLE;

        @(negedge HCLK);
        req_valid = 1'b0;

        do @(posedge HCLK); while (!resp_valid);
        if ((resp_err !== exp_err) || !resp_last || (!exp_err && (resp_rdata !== exp_data))) begin
            $display("[FAIL] %s | RD addr=0x%08h got=0x%08h exp=0x%08h err=%0b (exp %0b) last=%0b",
                     tag, addr, resp_rdata, exp_data, resp_err, exp_err, resp_last);
            err_cnt++;
        end
    endtask

    task automatic do_burst4_write(
        input logic [31:0] addr,
        input logic [2:0]  burst_type,
        input logic [31:0] data_arr [0:3],
        input bit          inject_busy,
        input string       tag
    );
        @(negedge HCLK);
        while (!req_ready) @(negedge HCLK);
        req_valid = 1'b1;
        req_addr  = addr;
        req_write = 1'b1;
        req_size  = SIZE_WORD;
        req_burst = burst_type;
        req_wdata = data_arr[0];

        @(negedge HCLK);
        req_valid = 1'b0;
        if (inject_busy) req_busy = 1'b1; // Chen BUSY ngay sau beat 0

        fork
            // Luong 1: Nap du lieu ghi moi khi req_wdata_ready = 1
            begin
                for (int i = 0; i < 4; i++) begin
                    do @(posedge HCLK); while (!req_wdata_ready);
                    @(negedge HCLK);
                    if (i < 3) req_wdata = data_arr[i + 1];
                end
            end
            // Luong 2: Nha req_busy sau 2 chu ky (neu co bat inject_busy)
            begin
                if (inject_busy) begin
                    repeat (2) @(negedge HCLK);
                    req_busy = 1'b0;
                end
            end
            // Luong 3: Hung du 4 phan hoi ghi
            begin
                for (int j = 0; j < 4; j++) begin
                    do @(posedge HCLK); while (!resp_valid);
                    if (resp_err || (resp_last !== (j == 3))) begin
                        $display("[FAIL] %s | Burst4 WR beat %0d: err=%0b last=%0b",
                                 tag, j, resp_err, resp_last);
                        err_cnt++;
                    end
                end
            end
        join
    endtask

    task automatic do_burst4_read(
        input logic [31:0] addr,
        input logic [2:0]  burst_type,
        input logic [31:0] exp_arr [0:3],
        input bit          inject_busy,
        input string       tag
    );
        @(negedge HCLK);
        while (!req_ready) @(negedge HCLK);
        req_valid = 1'b1;
        req_addr  = addr;
        req_write = 1'b0;
        req_size  = SIZE_WORD;
        req_burst = burst_type;

        @(negedge HCLK);
        req_valid = 1'b0;
        if (inject_busy) req_busy = 1'b1;

        fork
            begin
                if (inject_busy) begin
                    repeat (2) @(negedge HCLK);
                    req_busy = 1'b0;
                end
            end
            begin
                for (int r = 0; r < 4; r++) begin
                    do @(posedge HCLK); while (!resp_valid);
                    if (resp_err || (resp_rdata !== exp_arr[r]) || (resp_last !== (r == 3))) begin
                        $display("[FAIL] %s | Burst4 RD beat %0d: got=0x%08h exp=0x%08h err=%0b last=%0b",
                                 tag, r, resp_rdata, exp_arr[r], resp_err, resp_last);
                        err_cnt++;
                    end
                end
            end
        join
    endtask

    //==========================================================================
    // 4. CHUOI KICH BAN DIRECTED TEST CHINH
    //==========================================================================
    initial begin
        err_cnt    = 0;
        HRESETn    = 1'b0;
        req_valid  = 1'b0;
        req_busy   = 1'b0;
        burst_cont = 1'b0;
        req_addr   = 32'd0;
        req_write  = 1'b0;
        req_size   = SIZE_WORD;
        req_burst  = BURST_SINGLE;
        req_wdata  = 32'd0;

        $display("=========================================================");
        $display("      BAT DAU DIRECTED TESTBENCH CHO TOP_AHB");
        $display("=========================================================");

        // ---------------------------------------------------------------------
        // TC1: Kiem tra trang thai Reset (MUX -> SEL_DEF, Sub_Def -> ST_OKAY)
        // ---------------------------------------------------------------------
        err_before = err_cnt;
        repeat (3) @(posedge HCLK);
        if (HTRANS !== 2'b00 || HREADY !== 1'b1 || resp_valid !== 1'b0) begin
            $display("[FAIL] TC1 Reset sai: HTRANS=%b HREADY=%b resp_valid=%b",
                     HTRANS, HREADY, resp_valid);
            err_cnt++;
        end
        @(negedge HCLK) HRESETn = 1'b1;
        @(posedge HCLK);
        if (err_cnt == err_before) $display("[PASS] TC1: Reset sach (HREADY=1, HTRANS=IDLE)");

        // ---------------------------------------------------------------------
        // TC2: Single R/W & Little-Endian Byte-Lane tren Sub 1 (0 Wait State)
        // ---------------------------------------------------------------------
        err_before = err_cnt;
        do_single_write(32'h0000_0000, 32'h1122_3344, SIZE_WORD, 1'b0, "TC2_W_WORD");
        do_single_read (32'h0000_0000, SIZE_WORD, 32'h1122_3344, 1'b0, "TC2_R_WORD");

        do_single_write(32'h0000_0001, 32'h0000_00AA, SIZE_BYTE, 1'b0, "TC2_W_BYTE1");
        do_single_read (32'h0000_0001, SIZE_BYTE, 32'h0000_00AA, 1'b0, "TC2_R_BYTE1");

        do_single_write(32'h0000_0002, 32'h0000_BEEF, SIZE_HALF, 1'b0, "TC2_W_HALF_HI");
        do_single_read (32'h0000_0000, SIZE_WORD, 32'hBEEF_AA44, 1'b0, "TC2_R_FINAL");
        if (err_cnt == err_before) $display("[PASS] TC2: Single R/W & Byte-Lane tren Sub 1 (0 WS)");

        // ---------------------------------------------------------------------
        // TC3: Single R/W tren Sub 2 (2 Wait States)
        // ---------------------------------------------------------------------
        err_before = err_cnt;
        do_single_write(32'h0001_0004, 32'hDEAD_CAFE, SIZE_WORD, 1'b0, "TC3_SUB2_W");
        do_single_read (32'h0001_0004, SIZE_WORD, 32'hDEAD_CAFE, 1'b0, "TC3_SUB2_R");
        do_single_write(32'h0001_0006, 32'h0000_5566, SIZE_HALF, 1'b0, "TC3_SUB2_WH");
        do_single_read (32'h0001_0004, SIZE_WORD, 32'h5566_CAFE, 1'b0, "TC3_SUB2_R2");
        if (err_cnt == err_before) $display("[PASS] TC3: Single R/W tren Sub 2 (2 Wait States)");

        // ---------------------------------------------------------------------
        // TC4: Chuyen kenh lien tuc Sub 1 <-> Sub 2 <-> Sub 3 (Address_Decoder + MUX)
        // ---------------------------------------------------------------------
        err_before = err_cnt;
        do_single_write(32'h0000_0020, 32'hAAAA_1111, SIZE_WORD, 1'b0, "TC4_W_S1");
        do_single_write(32'h0001_0020, 32'hBBBB_2222, SIZE_WORD, 1'b0, "TC4_W_S2");
        do_single_write(32'h0002_0020, 32'hCCCC_3333, SIZE_WORD, 1'b0, "TC4_W_S3");

        do_single_read (32'h0001_0020, SIZE_WORD, 32'hBBBB_2222, 1'b0, "TC4_R_S2");
        do_single_read (32'h0002_0020, SIZE_WORD, 32'hCCCC_3333, 1'b0, "TC4_R_S3");
        do_single_read (32'h0000_0020, SIZE_WORD, 32'hAAAA_1111, 1'b0, "TC4_R_S1");
        if (err_cnt == err_before) $display("[PASS] TC4: Chuyen kenh giua Sub 1 / Sub 2 / Sub 3");

        // ---------------------------------------------------------------------
        // TC5: Burst INCR4 Write & Read tren Sub 2 (2 Wait States moi beat)
        // ---------------------------------------------------------------------
        err_before = err_cnt;
        wbuf[0] = 32'h2000_0001;
        wbuf[1] = 32'h2000_0002;
        wbuf[2] = 32'h2000_0003;
        wbuf[3] = 32'h2000_0004;

        do_burst4_write(32'h0001_0030, BURST_INCR4, wbuf, 1'b0, "TC5_INCR4_WS");
        do_burst4_read (32'h0001_0030, BURST_INCR4, wbuf, 1'b0, "TC5_INCR4_WS");
        if (err_cnt == err_before) $display("[PASS] TC5: Burst INCR4 Write & Read tren Sub 2 (2 WS)");

        // ---------------------------------------------------------------------
        // TC6: Burst WRAP4 tren Sub 1 (0x48 -> 0x4C -> 0x40 -> 0x44)
        // ---------------------------------------------------------------------
        err_before = err_cnt;
        wbuf[0] = 32'hCC00_0048;
        wbuf[1] = 32'hCC00_004C;
        wbuf[2] = 32'hCC00_0040;
        wbuf[3] = 32'hCC00_0044;

        do_burst4_write(32'h0000_0048, BURST_WRAP4, wbuf, 1'b0, "TC6_WRAP4");
        // Doc kiem tra tung dia chi vat ly de chac chan da xoay vong dung ranh gioi 16B
        do_single_read (32'h0000_0040, SIZE_WORD, 32'hCC00_0040, 1'b0, "TC6_CHK_40");
        do_single_read (32'h0000_0044, SIZE_WORD, 32'hCC00_0044, 1'b0, "TC6_CHK_44");
        do_single_read (32'h0000_0048, SIZE_WORD, 32'hCC00_0048, 1'b0, "TC6_CHK_48");
        do_single_read (32'h0000_004C, SIZE_WORD, 32'hCC00_004C, 1'b0, "TC6_CHK_4C");
        do_burst4_read (32'h0000_0048, BURST_WRAP4, wbuf, 1'b0, "TC6_WRAP4");
        if (err_cnt == err_before) $display("[PASS] TC6: Burst WRAP4 xoay vong dung bien 16-byte");

        // ---------------------------------------------------------------------
        // TC7: Burst INCR4 + ST_BUSY & Burst INCR (burst_cont) tren Sub 3 (1 WS)
        // ---------------------------------------------------------------------
        err_before = err_cnt;
        wbuf[0] = 32'h3300_0010;
        wbuf[1] = 32'h3300_0011;
        wbuf[2] = 32'h3300_0012;
        wbuf[3] = 32'h3300_0013;

        // TC7a: INCR4 co chen req_busy = 1 giua chung
        do_burst4_write(32'h0002_0040, BURST_INCR4, wbuf, 1'b1, "TC7a_BUSY_WR");
        do_burst4_read (32'h0002_0040, BURST_INCR4, wbuf, 1'b1, "TC7a_BUSY_RD");

        // TC7b: BURST_INCR khong xac dinh do dai (doc dung 3 beat qua burst_cont)
        @(negedge HCLK);
        while (!req_ready) @(negedge HCLK);
        req_valid  = 1'b1;
        req_addr   = 32'h0002_0040;
        req_write  = 1'b0;
        req_size   = SIZE_WORD;
        req_burst  = BURST_INCR;
        burst_cont = 1'b1;

        @(negedge HCLK);
        req_valid  = 1'b0;

        fork
            // Ha burst_cont = 0 sau khi 2 beat dau qua Pha Dia chi -> beat thu 3 la beat cuoi
            begin
                automatic int ap_cnt = 0;
                while (ap_cnt < 2) begin
                    @(posedge HCLK);
                    if (HTRANS[1] && HREADY) ap_cnt++;
                end
                @(negedge HCLK);
                burst_cont = 1'b0;
            end
            // Kiem tra dung 3 phan hoi va resp_last bat o beat thu 3 (r == 2)
            begin
                for (int r = 0; r < 3; r++) begin
                    do @(posedge HCLK); while (!resp_valid);
                    if (resp_err || (resp_rdata !== wbuf[r]) || (resp_last !== (r == 2))) begin
                        $display("[FAIL] TC7b_INCR beat %0d: got=0x%08h exp=0x%08h err=%0b last=%0b",
                                 r, resp_rdata, wbuf[r], resp_err, resp_last);
                        err_cnt++;
                    end
                end
            end
        join
        if (err_cnt == err_before) $display("[PASS] TC7: INCR4 + ST_BUSY & BURST_INCR (burst_cont) tren Sub 3");

        // ---------------------------------------------------------------------
        // TC8: Default Subordinate (Sub_Def) tra ERROR 2 chu ky & Phuc hoi
        // ---------------------------------------------------------------------
        err_before = err_cnt;

        // TC8a: Doc Burst INCR4 vao vung dia chi trong 0x0003_0000 -> phai huy ve IDLE
        @(negedge HCLK);
        while (!req_ready) @(negedge HCLK);
        req_valid = 1'b1;
        req_addr  = 32'h0003_0000;
        req_write = 1'b0;
        req_size  = SIZE_WORD;
        req_burst = BURST_INCR4;

        @(negedge HCLK);
        req_valid = 1'b0;

        do @(posedge HCLK); while (!resp_valid);
        if (!resp_err || !resp_last || (HTRANS !== 2'b00)) begin
            $display("[FAIL] TC8a Sub_Def Burst Abort: err=%0b last=%0b HTRANS=%b",
                     resp_err, resp_last, HTRANS);
            err_cnt++;
        end

        // TC8b: Ghi vao vung dia chi trong 0x0004_0010 -> phai tra ERROR
        do_single_write(32'h0004_0010, 32'hBAD0_0BAD, SIZE_WORD, 1'b1, "TC8b_DEF_WR_ERR");

        // TC8c: Phuc hoi doc lai du lieu cu tren Sub 1 va Sub 2
        do_single_read (32'h0000_0000, SIZE_WORD, 32'hBEEF_AA44, 1'b0, "TC8c_REC_S1");
        do_single_read (32'h0001_0020, SIZE_WORD, 32'hBBBB_2222, 1'b0, "TC8c_REC_S2");
        if (err_cnt == err_before) $display("[PASS] TC8: Sub_Def ERROR 2 chu ky, huy Burst & Phuc hoi");

        // ---------------------------------------------------------------------
        // TONG KET
        // ---------------------------------------------------------------------
        repeat (5) @(posedge HCLK);
        $display("=========================================================");
        if (err_cnt == 0)
            $display("   ALL 8 DIRECTED TESTS PASSED (0 ERRORS)!");
        else
            $display("   DIRECTED TEST FAILED (%0d ERRORS)!", err_cnt);
        $display("=========================================================");
        $finish;
    end

endmodule

