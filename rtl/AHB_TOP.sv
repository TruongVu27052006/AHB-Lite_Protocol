module AHB_TOP (
    //==========================================================
    //1. System Clock & Reset
    //==========================================================
    input  logic        HCLK,
    input  logic        HRESETn,

    //==========================================================
    //2. Core
    //==========================================================
    input  logic        req_valid,
    input  logic        req_busy,
    input  logic        burst_cont,
    output logic        req_ready,
    input  logic [31:0] req_addr,
    input  logic        req_write,
    input  logic [2:0]  req_size,
    input  logic [2:0]  req_burst,
    input  logic [31:0] req_wdata,
    output logic        req_wdata_ready,
    output logic [31:0] resp_rdata,
    output logic        resp_valid,
    output logic        resp_err,
    output logic        resp_last,

    //==========================================================
    //3. Sub1 2 3 
    //==========================================================
    output logic [31:0] HADDR,
    output logic [1:0]  HTRANS,
    output logic        HWRITE,
    output logic [2:0]  HSIZE,
    output logic [2:0]  HBURST,
    output logic [31:0] HWDATA,
    output logic        HREADY,         // Noi vao HREADYIN cua Sub 1, 2, 3

    output logic        HSEL_1,
    output logic        HSEL_2,
    output logic        HSEL_3,

    // Input Sub1
    input  logic [31:0] HRDATA_1,
    input  logic        HRESP_1,
    input  logic        HREADYOUT_1,

    // Input Sub2
    input  logic [31:0] HRDATA_2,
    input  logic        HRESP_2,
    input  logic        HREADYOUT_2,

    // Input Sub3
    input  logic [31:0] HRDATA_3,
    input  logic        HRESP_3,
    input  logic        HREADYOUT_3
);

    //==========================================================
    // INTERNAL SIGNAL
    //==========================================================
    // Day tu Manager sang Address_Decoder
    logic [31:0] haddr_i;

    // Day tu Manager sang Sub_Def
    logic [1:0]  htrans_i;
    

    // Day phan hoi tu MUX ve Manager
    logic [31:0] hrdata_i;
    logic        hresp_i;
    logic        hready_i;

    // Day tu Address_Decoder sang MUX
    logic [1:0]  mux_sel_i;

    // Day tu Address_Decoder sang Sub_Def
    logic        hsel_def_i;

    // Day phan hoi tu Sub_Def sang MUX
    logic [31:0] hrdata_def_i;
    logic        hresp_def_i;
    logic        hreadyout_def_i;

    //==========================================================
    //1. Manager
    //==========================================================
    Manager u_Manager (
        .HCLK            (HCLK),
        .HRESETn         (HRESETn),

        //Manager --> Core 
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

        // Manager --> Sub
        .HTRANS          (htrans_i),
        .HADDR           (haddr_i),
        .HSIZE           (HSIZE),
        .HWRITE          (HWRITE),
        .HBURST          (HBURST),
        .HWDATA          (HWDATA),
        .HRDATA          (hrdata_i),
        .HREADY          (hready_i),
        .HRESP           (hresp_i)
    );

    //==========================================================
    //2. Address_Decoder 
    //==========================================================
    Address_Decoder u_Address_Decoder (
        .HADDR    (haddr_i),
        .HSEL_1   (HSEL_1),
        .HSEL_2   (HSEL_2),
        .HSEL_3   (HSEL_3),
        .HSEL_DEF (hsel_def_i),
        .mux_sel  (mux_sel_i)
    );

    //==========================================================
    //3. MUX 
    //==========================================================
    MUX u_MUX (
        .HCLK          (HCLK),
        .HRESETn       (HRESETn),
        .mux_sel       (mux_sel_i),

        //Sub 1
        .HRDATA_1      (HRDATA_1),
        .HRESP_1       (HRESP_1),
        .HREADYOUT_1   (HREADYOUT_1),

        //Sub 2
        .HRDATA_2      (HRDATA_2),
        .HRESP_2       (HRESP_2),
        .HREADYOUT_2   (HREADYOUT_2),

        //Sub 3
        .HRDATA_3      (HRDATA_3),
        .HRESP_3       (HRESP_3),
        .HREADYOUT_3   (HREADYOUT_3),

        //Sub_Def
        .HRDATA_DEF    (hrdata_def_i),
        .HRESP_DEF     (hresp_def_i),
        .HREADYOUT_DEF (hreadyout_def_i),

        //Output
        .HRDATA        (hrdata_i),
        .HRESP         (hresp_i),
        .HREADY        (hready_i)
    );

    //==========================================================
    //4. Sub_Def 
    //==========================================================
    Sub_Def u_Sub_Def (
        .HCLK          (HCLK),
        .HRESETn       (HRESETn),
        .HTRANS        (htrans_i),
        .HSEL_DEF      (hsel_def_i),
        .HREADYIN      (hready_i),
        .HRDATA_DEF    (hrdata_def_i),
        .HRESP_DEF     (hresp_def_i),
        .HREADYOUT_DEF (hreadyout_def_i)
    );

    // Xuat day noi bo ra ngoai 
    assign HADDR  = haddr_i;
    assign HTRANS = htrans_i;
    assign HREADY = hready_i;

endmodule
