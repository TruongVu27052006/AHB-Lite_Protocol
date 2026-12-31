module Manager(

    //==========================================================
    //1. System Signals
    //==========================================================
    input  logic        HCLK,
    input  logic        HRESETn,

    //==========================================================
    //2. Core Interface
    //==========================================================
    // Request Control & Address
    input  logic        req_valid,
    input  logic        req_busy,
    input  logic        burst_cont,
    output logic        req_ready,
    input  logic [31:0] req_addr,
    input  logic        req_write,
    input  logic [2:0]  req_size,
    input  logic [2:0]  req_burst,

    // Write Data Path 
    input  logic [31:0] req_wdata,
    output logic        req_wdata_ready,

    // Read Data & Response Path 
    output logic [31:0] resp_rdata,
    output logic        resp_valid,
    output logic        resp_err,
    output logic        resp_last,

    //=========================================================
    //3. AMBA 3 AHB-Lite Interface
    //=========================================================
    output logic [1:0]  HTRANS,
    output logic [31:0] HADDR,
    output logic [2:0]  HSIZE,
    output logic        HWRITE,
    output logic [2:0]  HBURST,
    output logic [31:0] HWDATA,

    input  logic [31:0] HRDATA,
    input  logic        HREADY,
    input  logic        HRESP    
);

    //=========================================================
    // INTERNAL SIGNALS
    //=========================================================
    //1. Constant & Encoding 
    typedef enum logic [1:0] {
        ST_IDLE   = 2'b00,
        ST_BUSY   = 2'b01,
        ST_NONSEQ = 2'b10,
        ST_SEQ    = 2'b11
    } htrans_t;

    localparam logic [2:0] BURST_SINGLE = 3'b000;
    localparam logic [2:0] BURST_INCR   = 3'b001;
    localparam logic [2:0] BURST_WRAP4  = 3'b010;
    localparam logic [2:0] BURST_INCR4  = 3'b011;
    localparam logic [2:0] BURST_WRAP8  = 3'b100;
    localparam logic [2:0] BURST_INCR8  = 3'b101;
    localparam logic [2:0] BURST_WRAP16 = 3'b110;
    localparam logic [2:0] BURST_INCR16 = 3'b111;

    localparam logic [2:0] SIZE_BYTE     = 3'b000;
    localparam logic [2:0] SIZE_HALFWORD = 3'b001;
    localparam logic [2:0] SIZE_WORD     = 3'b010;

    //2. FSM Controller --> ADDR_CTRL_GEN
    htrans_t current_state, next_state;

    logic cmd_accept;   // Cap nhat lenh moi tu Core
    logic addr_step_en; // Cap nhat HADDR = next_addr & Giam BEAT_COUNTER

    //3. ADDR_CTRL_GEN
    //A. CTRL_REG (Giu thong tin o Address Phase)
    logic [31:0] haddr_reg;
    logic [2:0]  hsize_reg;
    logic        hwrite_reg;
    logic [2:0]  hburst_reg;

    //B. BEAT_COUNTER
    logic [3:0] init_cnt;
    logic [3:0] beat_cnt_dec; 
    logic [3:0] beat_cnt;   // Dem nguoc so nhip con lai, toi da 16 beat
    logic       last_beat;  // Beat cuoi cung cua chuoi burst

    //C. NEXT_ADDR_GEN
    logic [31:0] step;
    logic [31:0] incr_addr;
    logic [31:0] wrap_mask;
    logic [31:0] wrap_addr;
    logic        is_wrap;
    logic [31:0] next_addr; // Dia chi tinh truoc cho nhip ke tiep (WRAP/INCR)

    //4. PIPELINE REG (EN = HREADY)
    logic       is_incr;
    logic       last_dp_in;

    logic [1:0] haddr_dp;   // Luu haddr_reg [1:0] sang Data Phase (Chon lan Byte)
    logic [2:0] hsize_dp;   // Luu hsize_reg sang Data Phase (SIZE_BYTE - SIZE_HALFWORD - SIZE WORD)
    logic       hwrite_dp;
    logic       valid_dp;   // Luu HTRANS[1] (1 = NONSEQ/SEQ, 0 = IDLE/BUSY)
    logic       last_dp;    // Luu last_beat sang Data Phase

    //5. DATA_PATH
    //A. Nhanh GHI
    logic        wdata_en; 
    logic [31:0] wdata_dp;
    logic [31:0] wdata_byte;
    logic [31:0] wdata_half;
    logic [31:0] wdata_aligned; // Ghi can le  
    logic        write_dp_en;

    //B. Nhanh DOC 
    logic [31:0] rdata_byte;
    logic [31:0] rdata_half; 

    //6. RESP_ERR_LOGIC 
    logic err_abort;    // Gap chu ki 1 cua ERR (HRESP & valid_dp) --> Bao FSM huy va tra ve IDLE
    logic dphase_done;  // Hoan tat 1 nhip du lieu that (valid_dp & HREADY)
    logic last_or_err;  

    //=========================================================
    //1. FSM CONTROLLER
    //=========================================================
    // Ma hoa enum noi thang ra bus HTRANS (Moore)
    assign HTRANS = current_state;

    //1.1 Sequential Logic 
    always_ff @(negedge HRESETn or posedge HCLK) begin 
        if(!HRESETn) begin 
            current_state <= ST_IDLE;
        end
        else begin 
            current_state <= next_state;
        end  
    end

    //1.2 Combinational Logic 
    always_comb begin 

        // Gia tri mac dinh chong sinh Latch 
        next_state   = current_state;
        cmd_accept   = 1'b0;
        addr_step_en = 1'b0;
        req_ready    = 1'b0;

        // Quy tac toan cuc 1: Chu ki 1 cua ERROR (HRESP = 1 & HREADY = 0) --> Bao FSM huy ve IDLE 
        if(err_abort) begin 
            next_state = ST_IDLE;
        end

        // Quy tac toan cuc 2: Chi chuyen TT khi (HRESP = 0 & HREADY = 1)
        else if(!HRESP && HREADY) begin 
            case(current_state)
                ST_IDLE : begin 
                    req_ready = 1'b1;   // Bao Core san sang nhan lenh moi 
                    if(req_valid) begin 
                        next_state = ST_NONSEQ;
                        cmd_accept = 1'b1;
                    end 
                end

                ST_NONSEQ : begin 

                    // Ket thuc neu la SINGLE hoac la INCR khong xac dinh NHUNG chi co 1 BEAT
                    if((hburst_reg == BURST_SINGLE) || ((hburst_reg == BURST_INCR) && !burst_cont)) begin 
                        next_state = ST_IDLE;
                    end
                    else begin 
                    
                        // Bat addr_step_en cho ca 2 mui ten: NONSEQ->BUSY va NONSEQ->SEQ
                        addr_step_en = 1'b1;
                        if(req_busy) begin 
                            next_state = ST_BUSY;
                        end
                        else begin 
                            next_state = ST_SEQ;
                        end  
                    end  
                end

                ST_SEQ : begin 
                    
                    // Ket thuc neu Burst co dinh toi beat cuoi hoac INCR khong xac dinh bao dung 
                    if(((hburst_reg != BURST_INCR) && last_beat) || ((hburst_reg == BURST_INCR) && !burst_cont)) begin 
                        next_state = ST_IDLE;
                    end
                    else begin 

                        // Bat addr_step_en cho ca 2 mui ten: SEQ->SEQ va SEQ->BUSY
                        addr_step_en = 1'b1;
                        if(req_busy) begin 
                            next_state = ST_BUSY;
                        end
                        else begin 
                            next_state = ST_SEQ;
                        end   
                    end  
                end

                ST_BUSY : begin 
                    
                    // Theo SPEC, chi INCR khong xac dinh moi duoc ket thuc ngay sau BUSY 
                    if((hburst_reg == BURST_INCR) && !burst_cont) begin 
                        next_state = ST_IDLE;
                    end
                    else begin 
                        if(!req_busy) begin 

                            // Khong bat addr_step_en vi Address da duoc cap nhat tu luc vao BUSY
                            next_state = ST_SEQ;
                        end

                        // Neu req_busy thi van la BUSY --> Khoi can ghi 
                    end  
                end

                default : begin 
                    next_state = ST_IDLE;
                end    
            endcase
        end  

    // Quy tac toan cuc 3 & 4: Khi Wait State (HRESP = 0 & HREADY = 0) hoac Chu ki 2 cua ERROR (HRESP = 1 & HREADY = 1)
    // --> Giu nguyen current_state va tat toan bo lenh dieu khien 

    end  

    //=========================================================
    //2. ADDR_CTRL_GEN
    //=========================================================
    // Tang 1: CTRL_REG
    // Noi thang cac thanh ghi ra BUS 
    assign HADDR  = haddr_reg;
    assign HSIZE  = hsize_reg;
    assign HBURST = hburst_reg;
    assign HWRITE = hwrite_reg;

    always_ff @(negedge HRESETn or posedge HCLK) begin 
        if(!HRESETn) begin 
            haddr_reg  <= 32'd0;
            hsize_reg  <= SIZE_BYTE;
            hburst_reg <= BURST_SINGLE;
            hwrite_reg <= 1'b0;
        end
        else begin 
            if(cmd_accept) begin 
                haddr_reg  <= req_addr;
                hsize_reg  <= req_size;
                hburst_reg <= req_burst;
                hwrite_reg <= req_write;
            end
            else if(addr_step_en) begin 
                haddr_reg <= next_addr;
            end 
        end  
    end

    // Tang 2: NEXT_ADDR
    // A. Step LUT: Giai ma buoc nhay dia chi 
    always_comb begin 
        case(hsize_reg)
            SIZE_BYTE     : step = 32'd1;
            SIZE_HALFWORD : step = 32'd2;
            SIZE_WORD     : step = 32'd4;
            default       : step = 32'd1;
        endcase
    end

    //B. Bo cong Adder 
    assign incr_addr = haddr_reg + step;

    //C. WRAP_MASK_LUT
    always_comb begin 
        case({hburst_reg, hsize_reg})

            // WRAP4
            {BURST_WRAP4, SIZE_BYTE}   : wrap_mask = 32'h0000_0003;
            {BURST_WRAP4, SIZE_HALFWORD} : wrap_mask = 32'h0000_0007;
            {BURST_WRAP4, SIZE_WORD}     : wrap_mask = 32'h0000_000F;

            //WRAP8
            {BURST_WRAP8, SIZE_BYTE}   : wrap_mask = 32'h0000_0007;
            {BURST_WRAP8, SIZE_HALFWORD} : wrap_mask = 32'h0000_000F;
            {BURST_WRAP8, SIZE_WORD}     : wrap_mask = 32'h0000_001F;

            //WRAP16
            {BURST_WRAP16, SIZE_BYTE}   : wrap_mask = 32'h0000_000F;
            {BURST_WRAP16, SIZE_HALFWORD} : wrap_mask = 32'h0000_001F;
            {BURST_WRAP16, SIZE_WORD}     : wrap_mask = 32'h0000_003F;

            default                       : wrap_mask = 32'h0000_0000;
        endcase
    end

    // D. Hop 1 OR Hop 2
    assign wrap_addr = (~wrap_mask & haddr_reg) | (wrap_mask & incr_addr);

    //E. Giai ma hburst_reg thanh co 1 bit is_wrap 
    assign is_wrap = (~hburst_reg[0]) & (hburst_reg[1] | hburst_reg[2]);

    //F. MUX 2:1 --> Tao ra next_addr
    assign next_addr = is_wrap ? wrap_addr : incr_addr;

    // Tang 3: BEAT_COUNTER
    //A. BURST_LEN_LUT 
    always_comb begin 
        case(req_burst)
            BURST_SINGLE,
            BURST_INCR    : init_cnt = 4'd0;

            // INCR4/WRAP4
            BURST_INCR4,
            BURST_WRAP4   : init_cnt = 4'd3;

            // INCR8/WRAP8
            BURST_INCR8,
            BURST_WRAP8   : init_cnt = 4'd7;

            // INCR16/WRAP16
            BURST_INCR16,
            BURST_WRAP16 : init_cnt = 4'd15;

            default       : init_cnt = 4'd0;
        endcase
    end

    //B. Bo tru Subtract 1 
    assign beat_cnt_dec = beat_cnt - 4'd1;

    //C. DFF beat_cnt [3:0]
    always_ff @(negedge HRESETn or posedge HCLK) begin 
        if(!HRESETn) begin 
            beat_cnt <= 4'd0;
        end
        else begin 
            if(err_abort) begin 
                beat_cnt <= 4'd0;
            end
            else if(cmd_accept) begin 
                beat_cnt <= init_cnt;
            end
            else if(addr_step_en && !last_beat) begin 
                beat_cnt <= beat_cnt_dec;
            end   
        end 
    end

    //D. Comparitor
    assign last_beat = (beat_cnt == 4'd0); 

    //=========================================================
    //3. PIPELINE_REG
    //=========================================================    
    assign is_incr = (hburst_reg == BURST_INCR);
    assign last_dp_in = is_incr ? (~burst_cont) : last_beat;

    // Cum 5 thanh ghi DFF dung chung EN = HREADY 
    always_ff @(negedge HRESETn or posedge HCLK) begin 
        if(!HRESETn) begin 
            haddr_dp    <= 2'b00;
            hsize_dp    <= SIZE_BYTE;
            hwrite_dp   <= 1'b0;
            valid_dp    <= 1'b0;
            last_dp     <= 1'b0;
        end
        else if(HREADY) begin 
            haddr_dp  <= haddr_reg[1:0];
            hsize_dp  <= hsize_reg;
            hwrite_dp <= hwrite_reg;
            valid_dp  <= current_state[1];
            last_dp   <= last_dp_in;
        end   
    end

    //=========================================================
    //4. DATA_PATH
    //=========================================================
    // NHANH GHI 
    assign wdata_en = current_state[1] & hwrite_reg & HREADY;   // Cong AND
    assign req_wdata_ready = wdata_en; 

    // Thanh ghi DFF 
    always_ff @(negedge HRESETn or posedge HCLK) begin 
        if(!HRESETn) begin 
            wdata_dp <= 32'd0;
        end
        else if(wdata_en) begin 
            wdata_dp <= req_wdata;
        end  
    end

    // Khung BYTE (MUX 4:1)
    always_comb begin 
        case(haddr_dp)
            2'b00   : wdata_byte = {24'd0, wdata_dp[7:0]};
            2'b01   : wdata_byte = {16'd0, wdata_dp[7:0], 8'd0};
            2'b10   : wdata_byte = {8'd0, wdata_dp[7:0], 16'd0};
            2'b11   : wdata_byte = {wdata_dp[7:0], 24'd0};
            default : wdata_byte = 32'd0;
        endcase
    end

    // Khung HALFWORD (MUX 2:1)
    always_comb begin 
        case(haddr_dp[1])
            1'b0    : wdata_half = {16'd0, wdata_dp[15:0]};
            1'b1    : wdata_half = {wdata_dp[15:0], 16'd0};
            default : wdata_half = 32'd0;
        endcase
    end

    // MUX 3:1
    always_comb begin 
        case(hsize_dp)
            SIZE_BYTE      : wdata_aligned = wdata_byte;
            SIZE_HALFWORD  : wdata_aligned = wdata_half;
            SIZE_WORD      : wdata_aligned = wdata_dp;
            default        : wdata_aligned = 32'd0;
        endcase
    end

    // write_dp_en 
    assign write_dp_en = valid_dp & hwrite_dp;

    // MUX 2:1
    assign HWDATA = write_dp_en ? wdata_aligned : 32'd0;     

    // Nhanh DOC 
    // Khung BYTE (MUX 4:1)
    always_comb begin 
        case(haddr_dp)
            2'b00   : rdata_byte = {24'd0, HRDATA[7:0]};
            2'b01   : rdata_byte = {24'd0, HRDATA[15:8]};
            2'b10   : rdata_byte = {24'd0, HRDATA[23:16]};
            2'b11   : rdata_byte = {24'd0, HRDATA[31:24]};
            default : rdata_byte = 32'd0;
        endcase
    end

    // Khung HALFWORD (MUX 2:1)
    always_comb begin 
        case(haddr_dp[1])
            1'b0    : rdata_half = {16'd0, HRDATA[15:0]};
            1'b1    : rdata_half = {16'd0, HRDATA[31:16]};
            default : rdata_half = 32'd0;
        endcase
    end

    // MUX 3:1
    always_comb begin 
        case(hsize_dp)
            SIZE_BYTE     : resp_rdata = rdata_byte;
            SIZE_HALFWORD : resp_rdata = rdata_half;
            SIZE_WORD     : resp_rdata = HRDATA;
            default       : resp_rdata = 32'd0;
        endcase
    end

    //=========================================================
    //5. RESP_ERR_LOGIC
    //=========================================================
    // Cong AND 1 
    assign err_abort = valid_dp & HRESP;

    // Cong AND 2 
    assign dphase_done = valid_dp & HREADY;
    assign resp_valid = dphase_done;

    // Cong AND 3 
    assign resp_err = dphase_done & HRESP;

    // Cong AND 4
    assign last_or_err = last_dp | HRESP; 
    assign resp_last = dphase_done & last_or_err;








endmodule 