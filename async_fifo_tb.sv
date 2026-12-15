`timescale 1ns/1ps

module tb_async_fifo;

    localparam DEPTH      = 8 ;
    localparam DATA_WIDTH = 8;

    logic                  wclk;
    logic                  wrst_n;
    logic                  rclk;
    logic                  rrst_n;
    logic                  w_en;
    logic                  r_en;
    logic [DATA_WIDTH-1:0] data_in;
    logic                  full;
    logic                  empty;
    logic [DATA_WIDTH-1:0] data_out;

    //Scoreboard queue for expected fifo data
    logic [DATA_WIDTH-1:0] exp_q[$];
    logic [DATA_WIDTH-1:0] exp_data;

    int err_cnt = 0;

    //DUT instentiation
    asynchronous_fifo #( 
        .DEPTH      (DEPTH),
        .DATA_WIDTH (DATA_WIDTH)
    ) dut (
    .wclk      (wclk),
    .wrst_n    (wrst_n),
    .rclk      (rclk),
    .rrst_n    (rrst_n),
    .w_en      (w_en),
    .r_en      (r_en),
    .data_in   (data_in),
    .full      (full),
    .empty     (empty),
    .data_out  (data_out)
);


//asynchronous clocks: wclk = 50MHz (20ns), rclk ~14.29MHz (70ns)
initial wclk = 1'b0;
always #10 wclk = ~wclk;

initial rclk = 1'b0;
always #35 rclk = ~rclk;

//Stimulus
initial begin
    wrst_n = 1'b0;
    w_en = 1'b0;
    data_in = '0;

    repeat (6) @(posedge wclk);
    wrst_n = 1'b1;
    @(posedge wclk);

    //Phase 1: write 12 random words (will exercise FIFO full condition for DEPTH = 8)
    for (int i = 0; i < 12; i++ ) begin
        @(posedge wclk);
        if(!full) begin
            w_en = 1'b1;
            data_in = $urandom_range(0, 255);
            exp_q.push_back(data_in);
        end
        else begin
            w_en = 1'b0;
        end
    end 

    @(posedge wclk);
    w_en = 1'b0;

    //wait for the reader to drain before the second burst
    #600;

    //Phase 2: Interleaved writes
    for (int i = 0; i < 20 ; i++ ) begin
        @(posedge wclk);
        if(!full && (i % 2 == 0)) begin
            w_en = 1'b1;
            data_in = $urandom_range(0, 255);
            exp_q.push_back(data_in);
        end
        else begin
            w_en = 1'b0;
        end
    end

    @(posedge wclk);
    w_en = 1'b0;

end

//Read Stimulus and data checker
initial begin
    rrst_n = 1'b0;
    r_en = 1'b0;

    repeat(8) @(posedge rclk);
    rrst_n = 1'b1;
    @(posedge rclk);

    // check post reset empty state before first write reaches read domain
    if(empty !== 1'b1 ) begin
        $error("Time %0t: Expected empty = 1 after reset, got %b", $time, empty);
        err_cnt++;
    end

    //wait until at least one word is in scoreboard and fifo is not empty
    wait(exp_q.size() > 0 && !empty);

    //read words and compare against scoreboard
    for (int i = 0 ; i < 32 ; i++ ) begin
        @(posedge rclk);
        if(!empty && exp_q.size() > 0) begin
            r_en = 1'b1;
            exp_data = exp_q.pop_front();

            //with combinational data_out = fifo[b_rptr] check before pointer advances
            #1; // why the delay of 1?
            if(data_out !== exp_data) begin
                $error("Time %0t: Data mismatch! Expected 8'h%02h, got 8'h%02h", $time, exp_data, data_out);
                err_cnt++;
            end
            else begin
                $display("Time %0t: PASS - data = 8'h%02h", $time , data_out);
            end
        end
        else begin
            r_en = 1'b0;
        end

    end

    @(posedge rclk);
    r_en = 1'b0;

    #200;

    if(err_cnt == 0)
        $display("TEST PASSED with 0 errors.");
    else 
        $fatal(1, "TEST FAILED with %0d errors.", err_cnt);
    
    $finish;
    end

    //waveform dump
    initial begin
        $dumpfile("dump.vcd");
        $dumpvars(0, tb_async_fifo);
    end


endmodule