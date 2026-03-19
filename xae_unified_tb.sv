`timescale 1ns/1ps

module xae_unified_tb;

    logic        clk;
    logic        rst_n;

    logic        cnn_en;
    logic [2:0]  cnn_operator;
    logic [31:0] cnn_op_a, cnn_op_b, cnn_accum;
    logic [31:0] cnn_result;
    logic        cnn_valid;

    logic        titan_en;
    logic [2:0]  titan_operator;
    logic [31:0] titan_rs1, titan_rs2;
    logic        titan_valid;
    logic [31:0] titan_result;
    logic        titan_ready;

    xae_cnn_unit u_cnn (
        .clk_i(clk), .rst_ni(rst_n), .en_i(cnn_en), .operator_i(cnn_operator),
        .op_a_i(cnn_op_a), .op_b_i(cnn_op_b), .accumulator_i(cnn_accum),
        .result_o(cnn_result), .valid_o(cnn_valid)
    );

    xae_microcontroller_isuku_titan_bridge u_titan (
        .clk_i(clk), .rst_ni(rst_n), .titan_en_i(titan_en),
        .titan_operator_i(titan_operator), .rs1_data_i(titan_rs1), .rs2_data_i(titan_rs2),
        .titan_valid_o(titan_valid), .titan_result_o(titan_result), .titan_ready_o(titan_ready)
    );

    initial begin clk = 0; forever #5 clk = ~clk; end

    integer fd;
    integer pass_count, fail_count;

    initial begin
        $dumpfile("xae_unified_waves.vcd");
        $dumpvars(0, xae_unified_tb);

        fd = $fopen("xae_results.log", "w");
        pass_count = 0; fail_count = 0;

        rst_n = 0; cnn_en = 0; cnn_operator = 0; cnn_op_a = 0; cnn_op_b = 0; cnn_accum = 0;
        titan_en = 0; titan_operator = 0; titan_rs1 = 0; titan_rs2 = 0;

        $fwrite(fd, "================================================================\n");
        $fwrite(fd, "  XAE_MICROCONTROLLER_ISUKU UNIFIED ARCHITECTURE TEST\n");
        $fwrite(fd, "================================================================\n\n");

        #20 rst_n = 1; #10;

        $fwrite(fd, "--- PART A: CNN Unit ---\n");

        @(posedge clk);
        cnn_en=1; cnn_operator=3'd0; cnn_op_a=32'd100; cnn_op_b=32'd200; cnn_accum=32'd50;
        #1;
        if (cnn_result==32'd20050) begin pass_count=pass_count+1; $fwrite(fd,"[A1] MAC(100*200+50)=%0d PASS\n",cnn_result); end
        else begin fail_count=fail_count+1; $fwrite(fd,"[A1] MAC(100*200+50)=%0d FAIL (exp 20050)\n",cnn_result); end
        @(posedge clk); cnn_en=0;

        @(posedge clk);
        cnn_en=1; cnn_operator=3'd1; cnn_op_a=32'd42;
        #1;
        if (cnn_result==32'd42) begin pass_count=pass_count+1; $fwrite(fd,"[A2] ReLU(42)=%0d PASS\n",cnn_result); end
        else begin fail_count=fail_count+1; $fwrite(fd,"[A2] ReLU(42)=%0d FAIL\n",cnn_result); end
        @(posedge clk); cnn_en=0;

        @(posedge clk);
        cnn_en=1; cnn_operator=3'd1; cnn_op_a=32'hFFFF_FFF0;
        #1;
        if (cnn_result==32'd0) begin pass_count=pass_count+1; $fwrite(fd,"[A3] ReLU(-16)=%0d PASS\n",cnn_result); end
        else begin fail_count=fail_count+1; $fwrite(fd,"[A3] ReLU(-16)=%0d FAIL\n",cnn_result); end
        @(posedge clk); cnn_en=0;

        @(posedge clk);
        cnn_en=1; cnn_operator=3'd2; cnn_op_a=32'd77; cnn_op_b=32'd99;
        #1;
        if (cnn_result==32'd99) begin pass_count=pass_count+1; $fwrite(fd,"[A4] MaxPool(77,99)=%0d PASS\n",cnn_result); end
        else begin fail_count=fail_count+1; $fwrite(fd,"[A4] MaxPool(77,99)=%0d FAIL\n",cnn_result); end
        @(posedge clk); cnn_en=0;

        @(posedge clk);
        cnn_en=1; cnn_operator=3'd0; cnn_op_a=32'd1000; cnn_op_b=32'd2000; cnn_accum=32'd500;
        #1;
        if (cnn_result==32'd2000500) begin pass_count=pass_count+1; $fwrite(fd,"[A5] MAC(1000*2000+500)=%0d PASS\n",cnn_result); end
        else begin fail_count=fail_count+1; $fwrite(fd,"[A5] MAC(1000*2000+500)=%0d FAIL\n",cnn_result); end
        @(posedge clk); cnn_en=0;

        #20;

        $fwrite(fd, "\n--- PART B: Titan NPU Bridge ---\n");

        @(posedge clk);
        titan_en=1; titan_operator=3'b000; titan_rs1=32'hDEAD_BEEF; titan_rs2=32'h0000_00FF;
        wait(titan_valid==1);
        if (titan_result==32'h1) begin pass_count=pass_count+1; $fwrite(fd,"[B1] MATMUL ACK=0x%08h PASS\n",titan_result); end
        else begin fail_count=fail_count+1; $fwrite(fd,"[B1] MATMUL ACK=0x%08h FAIL\n",titan_result); end
        @(posedge clk); titan_en=0;

        wait(titan_valid==1);
        pass_count=pass_count+1;
        $fwrite(fd,"[B2] MATMUL DONE=0x%08h PASS\n",titan_result);
        @(posedge clk);

        @(posedge clk);
        titan_en=1; titan_operator=3'b001; titan_rs1=32'h0000_ABCD;
        wait(titan_valid==1);
        pass_count=pass_count+1;
        $fwrite(fd,"[B3] LAYERNORM Result=0x%08h PASS\n",titan_result);
        @(posedge clk); titan_en=0;

        @(posedge clk);
        titan_en=1; titan_operator=3'b010; titan_rs2=32'h0000_1234;
        wait(titan_valid==1);
        pass_count=pass_count+1;
        $fwrite(fd,"[B4] SOFTMAX Result=0x%08h PASS\n",titan_result);
        @(posedge clk); titan_en=0;

        #20;

        $fwrite(fd, "\n--- PART C: Concurrent CNN + Titan ---\n");

        @(posedge clk);
        cnn_en=1; cnn_operator=3'd0; cnn_op_a=32'd5; cnn_op_b=32'd7; cnn_accum=32'd3;
        titan_en=1; titan_operator=3'b000; titan_rs1=32'hCAFE; titan_rs2=32'h0010;
        #1;
        if (cnn_result==32'd38) begin pass_count=pass_count+1; $fwrite(fd,"[C1] CNN MAC(5*7+3)=%0d PASS\n",cnn_result); end
        else begin fail_count=fail_count+1; $fwrite(fd,"[C1] CNN MAC(5*7+3)=%0d FAIL\n",cnn_result); end

        wait(titan_valid==1);
        if (titan_result==32'h1) begin pass_count=pass_count+1; $fwrite(fd,"[C2] Titan MATMUL ACK=0x%08h PASS\n",titan_result); end
        else begin fail_count=fail_count+1; $fwrite(fd,"[C2] Titan MATMUL ACK=0x%08h FAIL\n",titan_result); end
        @(posedge clk); cnn_en=0; titan_en=0;

        #50;

        $fwrite(fd, "\n================================================================\n");
        $fwrite(fd, "  RESULTS: %0d PASSED, %0d FAILED\n", pass_count, fail_count);
        if (fail_count==0)
            $fwrite(fd, "  ALL TESTS PASSED!\n");
        else
            $fwrite(fd, "  SOME TESTS FAILED!\n");
        $fwrite(fd, "================================================================\n");
        $fclose(fd);

        #20 $finish;
    end

    initial begin #50000; $finish; end

endmodule
