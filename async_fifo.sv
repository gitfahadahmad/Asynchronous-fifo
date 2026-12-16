`timescale 1ns/1ps

//2 flip flp synchronizer

module synchronizer #(
    parameter     PTR_WIDTH = 3
    )(   
    input  logic                 clk,
    input  logic                 rst_n,
    input  logic  [PTR_WIDTH:0]  d_in,
    output logic  [PTR_WIDTH:0]  d_out
);

           logic [PTR_WIDTH:0] q1;

always_ff @(posedge clk or negedge rst_n) begin
    if(!rst_n) begin
        q1    <=0;
        d_out <=0;
    end
    else begin
        q1    <= d_in;
        d_out <=q1;
    end
end
endmodule


//write pointer handler
module wptr_handler #(
    parameter     PTR_WIDTH = 3)(
    input  logic               wclk,
    input  logic               wrst_n,
    input  logic               w_en,
    input  logic [PTR_WIDTH:0] g_rptr_sync,
    output logic [PTR_WIDTH:0] b_wptr,  
    output logic [PTR_WIDTH:0] g_wptr,
    output logic               full
);

logic                          wrap_around;
logic                          wfull;
logic            [PTR_WIDTH:0] b_wptr_next;
logic            [PTR_WIDTH:0] g_wptr_next;
logic            [PTR_WIDTH:0] b_rptr_sync;

assign b_wptr_next = b_wptr + (w_en & !full);
assign g_wptr_next = (b_wptr_next >> 1) ^ b_wptr_next;

//gray to binary
//assign b_rptr_sync = g_rptr_sync ^ {1'b0, b_rptr_sync[PTR_WIDTH-1:1]};
always_comb begin
	b_rptr_sync[PTR_WIDTH] = g_rptr_sync[PTR_WIDTH];

	for (int i = PTR_WIDTH-1; i>=0; i--) begin

	   b_rptr_sync[i]      = b_rptr_sync[i+1] ^ g_rptr_sync[i];
	end
end


assign wrap_around = b_rptr_sync[PTR_WIDTH] ^ b_wptr_next[PTR_WIDTH];
assign wfull       = wrap_around & (b_wptr_next[PTR_WIDTH-1:0] == b_rptr_sync[PTR_WIDTH-1:0]);

always_ff @( posedge wclk or negedge wrst_n ) begin 
    if(!wrst_n) begin
        b_wptr <= '0;
        g_wptr <= '0;
        full   <= '0;
    end
    else begin
        b_wptr <= b_wptr_next;
        g_wptr <= g_wptr_next;
        full   <= wfull;

    end
end

endmodule


//Read pointer Handler
module rptr_handler #( 
    parameter      PTR_WIDTH = 3) (
    input  logic                rclk,
    input  logic                r_en,
    input  logic                rrst_n,
    input  logic [PTR_WIDTH:0]  g_wptr_sync,
    output logic [PTR_WIDTH:0]  b_rptr,
    output logic [PTR_WIDTH:0]  g_rptr,
    output logic                empty

);
    
    logic        [PTR_WIDTH:0] b_rptr_next;
    logic        [PTR_WIDTH:0] g_rptr_next;
    logic        [PTR_WIDTH:0] b_wptr_sync;
    logic                      rempty;

    assign b_rptr_next = b_rptr + (r_en & !empty);

    //bin 2 gray
    assign g_rptr_next = b_rptr_next ^ (b_rptr_next >> 1);


    //gray to binary
    //assign b_wptr_sync = g_wptr_sync ^ {1'b0, b_wptr_sync[PTR_WIDTH-1:1]};
    always_comb begin
	b_wptr_sync [PTR_WIDTH] = g_wptr_sync[PTR_WIDTH];

	for (int i = PTR_WIDTH-1; i>=0; i--) begin

	   b_wptr_sync[i]       = b_wptr_sync[i+1] ^ g_wptr_sync[i];
	end
end
    
    assign rempty = (b_wptr_sync == b_rptr_next);

    always_ff @( posedge rclk or negedge rrst_n ) begin 

        if(!rrst_n)begin
            b_rptr <= '0;
            g_rptr <= '0;
            empty  <= '1;

        end
        else begin
            b_rptr <= b_rptr_next;
            g_rptr <= g_rptr_next;
            empty  <= rempty;
        end
    end


endmodule


//fifo_memory

module fifo_mem #(
    parameter    DEPTH=8, 
                 DATA_WIDTH = 8, 
                 PTR_WIDTH = 3)(
    input  logic                  wclk,
    input  logic                  w_en,
    input  logic                  rclk,
    input  logic                  r_en,
    input  logic [PTR_WIDTH:0]    b_wptr,
    input  logic [PTR_WIDTH:0]    b_rptr,
    input  logic [DATA_WIDTH-1:0] data_in,
    input  logic                  full,
    input  logic                  empty,
    output logic [DATA_WIDTH-1:0] data_out
);

//mem of the fifo
logic            [DATA_WIDTH-1:0] fifo [0:DEPTH-1];


always_ff @( posedge wclk ) begin 
    if(w_en & !full) begin
        fifo[b_wptr[PTR_WIDTH-1:0]] <= data_in;
    end

end

assign data_out = fifo[b_rptr[PTR_WIDTH-1:0]];

endmodule


//TOP MODULE

module asynchronous_fifo #(
    parameter     DEPTH=8, 
                  DATA_WIDTH=8) (
    input  logic                  wclk,
    input  logic                  wrst_n,
    input  logic                  rclk,
    input  logic                  rrst_n,
    input  logic                  w_en,
    input  logic                  r_en,
    input  logic [DATA_WIDTH-1:0] data_in,
    output logic                  full,
    output logic                  empty,
    output logic [DATA_WIDTH-1:0] data_out
);

parameter        PTR_WIDTH = $clog2(DEPTH);

logic            [PTR_WIDTH:0]    g_wptr_sync;
logic            [PTR_WIDTH:0]    g_rptr_sync;
logic            [PTR_WIDTH:0]    b_wptr;
logic            [PTR_WIDTH:0]    g_wptr;
logic            [PTR_WIDTH:0]    b_rptr;
logic            [PTR_WIDTH:0]    g_rptr;

synchronizer #(
    .PTR_WIDTH    (PTR_WIDTH))  // write pointer to read clock domain
sync_wptr (
    .clk          (rclk),
    .rst_n        (rrst_n),
    .d_in         (g_wptr),
    .d_out        (g_wptr_sync)
);

synchronizer #(
    .PTR_WIDTH    (PTR_WIDTH))  // read pointer to write clock domain
sync_rptr (
    .clk          (wclk),
    .rst_n        (wrst_n),
    .d_in         (g_rptr),
    .d_out        (g_rptr_sync)
);


wptr_handler #(
    .PTR_WIDTH(PTR_WIDTH))
wptr_h(
    .wclk        (wclk),
    .wrst_n      (wrst_n),
    .w_en        (w_en),
    .g_rptr_sync (g_rptr_sync),
    .b_wptr      (b_wptr),  
    .g_wptr      (g_wptr),
    .full        (full)
);

rptr_handler #(
    .PTR_WIDTH(PTR_WIDTH)) 
rptr_h(
    .rclk        (rclk),
    .r_en        (r_en),
    .rrst_n      (rrst_n),
    .g_wptr_sync (g_wptr_sync),
    .b_rptr      (b_rptr),
    .g_rptr      (g_rptr),
    .empty       (empty)
);

fifo_mem #(
    .DEPTH      (DEPTH), 
    .DATA_WIDTH (DATA_WIDTH), 
    .PTR_WIDTH  (PTR_WIDTH))
fifo_memory_async (
    .wclk       (wclk),
    .w_en       (w_en),
    .rclk       (rclk),
    .r_en       (r_en),
    .b_wptr     (b_wptr),
    .b_rptr     (b_rptr),
    .data_in    (data_in),
    .full       (full),
    .empty      (empty),
    .data_out   (data_out)
);

endmodule