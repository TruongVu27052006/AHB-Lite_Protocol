module Address_Decoder(

    //=====================================================
    //1. Address Input
    //=====================================================
    input  logic [31:0] HADDR,

    //=====================================================
    //2. Output Subordinate
    //=====================================================
    output logic        HSEL_1,
    output logic        HSEL_2,
    output logic        HSEL_3,
    output logic        HSEL_DEF,

    //=====================================================
    //3. Output MUX
    //=====================================================
    output logic [1:0]  mux_sel    
);

    //=====================================================
    //INTERNAL SIGNAL & MEMORY MAPPING 
    //=====================================================
    localparam logic [15:0] SUB1_ADDR = 16'h0000;
    localparam logic [15:0] SUB2_ADDR = 16'h0001;
    localparam logic [15:0] SUB3_ADDR = 16'h0002;

    logic [15:0] haddr_high;
    logic        hsel_1;
    logic        hsel_2;
    logic        hsel_3;
    logic        hsel_def;

    // Tang 1: Bo So Sanh (Comparitor)
    assign haddr_high = HADDR[31:16];
    assign hsel_1 = (haddr_high == SUB1_ADDR);
    assign hsel_2 = (haddr_high == SUB2_ADDR);
    assign hsel_3 = (haddr_high == SUB3_ADDR);

    // Tang 2 (Cong NOR)
    assign hsel_def = ~(hsel_1 | hsel_2 | hsel_3);

    assign HSEL_1 = hsel_1;
    assign HSEL_2 = hsel_2;
    assign HSEL_3 = hsel_3;
    assign HSEL_DEF = hsel_def;

    // Tang 3 Ma hoa Encoder 
    always_comb begin 
        if(hsel_1)      mux_sel = 2'b00;
        else if(hsel_2) mux_sel = 2'b01;
        else if(hsel_3) mux_sel = 2'b10;
        else            mux_sel = 2'b11;
    end 


    

endmodule
