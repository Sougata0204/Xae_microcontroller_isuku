`timescale 1ns/1ps

module xae_cnn_unit_tb;
    logic        clk;
    logic        rst_n;
    logic        en;
    logic [2:0]  operator;
    logic [31:0] op_a;
    logic [31:0] op_b;
    logic [31:0] accumulator;
    logic [31:0] result;
    logic        valid;

    xae_cnn_unit dut (
        .clk_i        (clk),
        .rst_ni       (rst_n),
        .en_i         (en),
        .operator_i   (operator),
        .op_a_i       (op_a),
        .op_b_i       (op_b),
        .accumulator_i(accumulator),
        .result_o     (result),
        .valid_o      (valid)
    );

    initial begin
        clk = 0;
        forever #5 clk = ~clk;
    end

    initial begin
        $dumpfile("xae_cnn_waves.vcd");
        $dumpvars(0, xae_cnn_unit_tb);

        en = 0;
        operator = 0;
        op_a = 0;
        op_b = 0;
        accumulator = 0;
        rst_n = 0;

        $display("Starting CNN Unit Test...");

        #20 rst_n = 1;

        $display("Testing MAC Instruction...");
        en = 1;
        operator = 3'd0;
        op_a = 32'd10;
        op_b = 32'd5;
        accumulator = 32'd0;
        #10;
        $display("Result: %d (Expected: 50)", result);

        $display("Testing ReLU Instruction (Negative input)...");
        operator = 3'd1;
        op_a = -32'd10;
        #10;
        $display("Result: %d (Expected: 0)", result);

        $display("Testing ReLU Instruction (Positive input)...");
        op_a = 32'd100;
        #10;
        $display("Result: %d (Expected: 100)", result);

        $display("Testing MaxPool Instruction...");
        operator = 3'd2;
        op_a = 32'd50;
        op_b = 32'd100;
        #10;
        $display("Result: %d (Expected: 100)", result);

        $display("CNN Unit Test Completed.");
        $finish;
    end

endmodule
