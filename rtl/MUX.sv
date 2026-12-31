module MUX (

    //=====================================================
    //1. System CLK
    //=====================================================
    input logic HCLK,
    input logic HRESETn,

    //=====================================================
    //2. Selected MUX 
    //=====================================================
    input logic [1:0]   mux_sel,

    //=====================================================
    //3. Sub1
    //=====================================================
    input logic [31:0]  HRDATA_1,
    input logic         HRESP_1,
    input logic         HREADYOUT_1,

    //=====================================================
    //4. Sub2
    //=====================================================
    input logic [31:0]  HRDATA_2,
    input logic         HRESP_2,
    input logic         HREADYOUT_2,

    //=====================================================
    //5. Sub3
    //=====================================================
    input logic [31:0]  HRDATA_3,
    input logic         HRESP_3,
    input logic         HREADYOUT_3,

    //=====================================================
    //6. Sub_Default
    //=====================================================
    input logic [31:0]  HRDATA_DEF,
    input logic         HRESP_DEF,
    input logic         HREADYOUT_DEF,

    //=====================================================
    //7. Output
    //=====================================================
    output logic [31:0] HRDATA,
    output logic        HRESP,
    output logic        HREADY
);

    //=====================================================
    //INTERNAL SIGNAL
    //=====================================================
    localparam logic [1:0] SEL_SUB1 = 2'b00;
    localparam logic [1:0] SEL_SUB2 = 2'b01;
    localparam logic [1:0] SEL_SUB3 = 2'b10;
    localparam logic [1:0] SEL_DEF  = 2'b11;

    logic [1:0] mux_sel_dp;
    logic       hready_i;

    // Tang 1: DFF 
    always_ff @(negedge HRESETn or posedge HCLK) begin 
        if(!HRESETn) begin 
            mux_sel_dp <= SEL_DEF;
        end
        else if(hready_i) begin 
            mux_sel_dp <= mux_sel;
        end  
    end

    // Tang 2: 3 Cong MUX 
    always_comb begin 
        case(mux_sel_dp)
            SEL_SUB1 : begin 
                HRDATA   = HRDATA_1;
                HRESP    = HRESP_1;
                hready_i = HREADYOUT_1;
            end
            SEL_SUB2 : begin 
                HRDATA   = HRDATA_2;
                HRESP    = HRESP_2;
                hready_i = HREADYOUT_2;
            end
            SEL_SUB3 : begin 
                HRDATA   = HRDATA_3;
                HRESP    = HRESP_3;
                hready_i = HREADYOUT_3;
            end
            default  : begin 
                HRDATA   = HRDATA_DEF;
                HRESP    = HRESP_DEF;
                hready_i = HREADYOUT_DEF;
            end
        endcase
    end

    // Xuat day noi bo ra ngoai 
    assign HREADY = hready_i;  

    

endmodule