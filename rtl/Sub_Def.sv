module Sub_Def(

    //==========================================================
    //1. System Clock & Reset
    //==========================================================
    input logic         HCLK,
    input logic         HRESETn,

    //==========================================================
    //2. INPUT
    //==========================================================
    input logic [1:0]   HTRANS,
    input logic         HSEL_DEF,
    input logic         HREADYIN,

    //==========================================================
    //3. OUTPUT 
    //==========================================================
    output logic [31:0] HRDATA_DEF,
    output logic        HRESP_DEF,
    output logic        HREADYOUT_DEF
);

    //==========================================================
    //INTERNAL SIGNAL
    //==========================================================

    typedef enum logic [1:0] {
        ST_OKAY = 2'b00,
        ST_ERR1 = 2'b01,
        ST_ERR2 = 2'b10
    } state_t;
    state_t current_state, next_state;

    logic err_req;

    // DK kich hoat loi 
    assign err_req = HSEL_DEF & HREADYIN & HTRANS[1];
    assign HRDATA_DEF = 32'd0;

    // SEQUENTIAL LOGIC 
    always_ff @(negedge HRESETn or posedge HCLK) begin 
        if(!HRESETn) begin 
            current_state <= ST_OKAY;
        end
        else begin 
            current_state <= next_state;
        end  
    end

    // COMBINATIONAL LOGIC 
    always_comb begin 
        
        // Gia tri mac dinh chong sinh Latch
        next_state    = ST_OKAY;
        HREADYOUT_DEF = 1'b1;
        HRESP_DEF     = 1'b0;

        case(current_state)
            
            ST_OKAY : begin 
                HREADYOUT_DEF              = 1'b1;
                HRESP_DEF                  = 1'b0;
                if(err_req)     next_state = ST_ERR1;
                else            next_state = ST_OKAY;
            end

            ST_ERR1 : begin 
                HREADYOUT_DEF = 1'b0;
                HRESP_DEF     = 1'b1;
                next_state    = ST_ERR2;
            end 

            ST_ERR2 : begin 
                HREADYOUT_DEF              = 1'b1;
                HRESP_DEF                  = 1'b1;
                if(err_req)     next_state = ST_ERR1;
                else            next_state = ST_OKAY;
            end

            default : begin 
                HREADYOUT_DEF              = 1'b1;
                HRESP_DEF                  = 1'b0;
                next_state                 = ST_OKAY;
            end 

        endcase
        
    end  



endmodule 
