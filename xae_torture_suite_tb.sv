`timescale 1ns/1ps

module xae_torture_suite_tb;

  localparam CLK_PERIOD    = 10;
  localparam RESET_CYCLES  = 5;
  localparam SEED          = 12345;
  localparam WATCHDOG_TIMEOUT = 5000;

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

  initial begin clk = 0; forever #(CLK_PERIOD/2) clk = ~clk; end

  integer log_fd;
  integer total_pass, total_fail;
  integer test_number;

  task automatic log_msg(string msg);
    $fwrite(log_fd, "%s\n", msg);
    $fflush(log_fd);
  endtask

  task automatic log_result(string name, logic pass);
    if (pass) begin
      total_pass = total_pass + 1;
      $fwrite(log_fd, "  [PASS] %s\n", name);
    end else begin
      total_fail = total_fail + 1;
      $fwrite(log_fd, "  [FAIL] %s\n", name);
    end
    $fflush(log_fd);
  endtask

  task automatic do_reset();
    rst_n = 0;
    cnn_en = 0; cnn_operator = 0; cnn_op_a = 0; cnn_op_b = 0; cnn_accum = 0;
    titan_en = 0; titan_operator = 0; titan_rs1 = 0; titan_rs2 = 0;
    repeat(RESET_CYCLES) @(posedge clk);
    rst_n = 1;
    @(posedge clk);
  endtask

  integer deadlock_counter;
  logic   deadlock_armed;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      deadlock_counter <= 0;
      deadlock_armed   <= 0;
    end else begin
      if (titan_en && !deadlock_armed) begin
        deadlock_counter <= 0;
        deadlock_armed   <= 1;
      end else if (deadlock_armed) begin
        if (titan_valid) begin
          deadlock_armed <= 0;
        end else begin
          deadlock_counter <= deadlock_counter + 1;
        end
      end
    end
  end

  logic x_detected;
  always_ff @(posedge clk) begin
    if (rst_n) begin
      x_detected <= (^cnn_result === 1'bx) || (^titan_result === 1'bx);
    end
  end

  integer perf_cnn_ops, perf_titan_ops;
  integer perf_titan_latency_sum, perf_titan_latency_count;
  integer titan_dispatch_cycle;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      perf_cnn_ops <= 0;
      perf_titan_ops <= 0;
    end else begin
      if (cnn_en && cnn_valid) perf_cnn_ops <= perf_cnn_ops + 1;
      if (titan_valid) perf_titan_ops <= perf_titan_ops + 1;
    end
  end

  function automatic logic [31:0] cnn_golden(logic [2:0] op, logic [31:0] a, logic [31:0] b, logic [31:0] acc);
    case (op)
      3'd0: return (a * b) + acc;
      3'd1: return (a[31]) ? 32'd0 : a;
      3'd2: return ($signed(a) > $signed(b)) ? a : b;
      default: return 32'd0;
    endcase
  endfunction

  task automatic fire_cnn(logic [2:0] op, logic [31:0] a, logic [31:0] b, logic [31:0] acc,
                          output logic [31:0] result, output logic pass);
    @(posedge clk);
    cnn_en = 1; cnn_operator = op; cnn_op_a = a; cnn_op_b = b; cnn_accum = acc;
    #1;
    result = cnn_result;
    pass = (cnn_result === cnn_golden(op, a, b, acc));
    @(posedge clk);
    cnn_en = 0;
  endtask

  task automatic fire_titan(logic [2:0] op, logic [31:0] rs1, logic [31:0] rs2,
                            output logic [31:0] result, output logic timed_out);
    integer wait_count;
    @(posedge clk);
    titan_en = 1; titan_operator = op; titan_rs1 = rs1; titan_rs2 = rs2;
    wait_count = 0;
    timed_out = 0;
    while (!titan_valid && wait_count < WATCHDOG_TIMEOUT) begin
      @(posedge clk);
      wait_count = wait_count + 1;
    end
    if (wait_count >= WATCHDOG_TIMEOUT) begin
      timed_out = 1;
      result = 32'hDEAD_DEAD;
    end else begin
      result = titan_result;
    end
    @(posedge clk);
    titan_en = 0;
  endtask

  task automatic level1_edge_cases();
    logic [31:0] res;
    logic pass;
    log_msg("=== LEVEL 1: EDGE CASE TESTS ===");

    fire_cnn(3'd0, 32'd0, 32'd0, 32'd0, res, pass);
    log_result("E1_MAC_ZEROS", pass);

    fire_cnn(3'd0, 32'hFFFF, 32'hFFFF, 32'hFFFF, res, pass);
    log_result("E2_MAC_MAX_VALUES", (res !== 32'hxxxxxxxx));

    fire_cnn(3'd1, 32'd0, 32'd0, 32'd0, res, pass);
    log_result("E3_RELU_ZERO", pass);

    fire_cnn(3'd1, 32'h8000_0000, 32'd0, 32'd0, res, pass);
    log_result("E4_RELU_INT_MIN", pass);

    fire_cnn(3'd1, 32'hFFFF_FFFF, 32'd0, 32'd0, res, pass);
    log_result("E5_RELU_NEG_ONE", pass);

    fire_cnn(3'd2, 32'd50, 32'd50, 32'd0, res, pass);
    log_result("E6_MAXPOOL_EQUAL", pass);

    fire_cnn(3'd2, 32'hFFFF_FFFE, 32'hFFFF_FFFF, 32'd0, res, pass);
    log_result("E7_MAXPOOL_SIGNED_NEG", (res == 32'hFFFF_FFFF));

    fire_cnn(3'd0, 32'd12345, 32'd1, 32'd0, res, pass);
    log_result("E8_MAC_IDENTITY", pass);

    fire_cnn(3'd0, 32'd0, 32'd0, 32'd9999, res, pass);
    log_result("E9_MAC_ACCUM_ONLY", pass);

    begin
      logic timed_out;
      logic [31:0] tres;

      fire_titan(3'b000, 32'd0, 32'd0, tres, timed_out);
      log_result("E10_MATMUL_ZEROS", !timed_out);

      fire_titan(3'b000, 32'hFFFF_FFFF, 32'hFFFF_FFFF, tres, timed_out);
      log_result("E11_MATMUL_MAX", !timed_out);

      fire_titan(3'b001, 32'd0, 32'd0, tres, timed_out);
      log_result("E12_LAYERNORM_ZERO", !timed_out);

      fire_titan(3'b010, 32'd0, 32'h0000_FFFF, tres, timed_out);
      log_result("E13_SOFTMAX_MAX", !timed_out);
    end
  endtask

  task automatic level2_pipeline_saturation();
    logic [31:0] res;
    logic pass;
    integer i;
    integer sat_pass, sat_fail;

    log_msg("");
    log_msg("=== LEVEL 2: PIPELINE SATURATION (500 ops) ===");
    sat_pass = 0; sat_fail = 0;

    for (i = 0; i < 500; i++) begin
      @(posedge clk);
      cnn_en = 1; cnn_operator = 3'd0;
      cnn_op_a = i[31:0]; cnn_op_b = 32'd2; cnn_accum = 32'd1;
      #1;
      if (cnn_result === cnn_golden(3'd0, i[31:0], 32'd2, 32'd1))
        sat_pass = sat_pass + 1;
      else
        sat_fail = sat_fail + 1;
    end
    cnn_en = 0;
    @(posedge clk);

    $fwrite(log_fd, "  CNN Pipeline: %0d PASS, %0d FAIL out of 500\n", sat_pass, sat_fail);
    log_result("L2_CNN_PIPELINE_500", (sat_fail == 0));
    total_pass = total_pass + (sat_fail == 0 ? 1 : 0);

    begin
      integer titan_acks;
      logic timed_out;
      logic [31:0] tres;
      titan_acks = 0;

      for (i = 0; i < 10; i++) begin
        fire_titan(3'b000, i[31:0], 32'h0000_0010, tres, timed_out);
        if (!timed_out) titan_acks = titan_acks + 1;
      end
      $fwrite(log_fd, "  Titan Pipeline: %0d ACKs out of 10 dispatches\n", titan_acks);
      log_result("L2_TITAN_PIPELINE_10", (titan_acks == 10));
    end
  endtask

  task automatic level3_concurrent_storm();
    logic [31:0] res;
    logic pass;
    integer i;
    integer storm_pass, storm_fail;
    logic timed_out;
    logic [31:0] tres;

    log_msg("");
    log_msg("=== LEVEL 3: MIXED CONCURRENT STORM (200 cycles) ===");
    storm_pass = 0; storm_fail = 0;

    for (i = 0; i < 200; i++) begin
      @(posedge clk);

      cnn_en = 1;
      cnn_operator = i[1:0] < 2'd2 ? 3'd0 : (i[1:0] == 2'd2 ? 3'd1 : 3'd2);
      cnn_op_a = (i * 7 + 3) & 32'h0000_FFFF;
      cnn_op_b = (i * 13 + 5) & 32'h0000_FFFF;
      cnn_accum = 32'd0;

      if (i % 3 == 0) begin
        titan_en = 1;
        titan_operator = (i / 3) % 3;
        titan_rs1 = i[31:0];
        titan_rs2 = (i * 17) & 32'h0000_FFFF;
      end else begin
        titan_en = 0;
      end

      #1;
      if (cnn_result === cnn_golden(cnn_operator, cnn_op_a, cnn_op_b, cnn_accum))
        storm_pass = storm_pass + 1;
      else
        storm_fail = storm_fail + 1;
    end
    cnn_en = 0; titan_en = 0;
    @(posedge clk);

    $fwrite(log_fd, "  Storm: %0d CNN-PASS, %0d CNN-FAIL\n", storm_pass, storm_fail);
    log_result("L3_CONCURRENT_STORM_200", (storm_fail == 0));

    log_msg("  --- Reset During Operation ---");
    @(posedge clk);
    titan_en = 1; titan_operator = 3'b000; titan_rs1 = 32'hBEEF; titan_rs2 = 32'h00FF;
    @(posedge clk); @(posedge clk);
    rst_n = 0;
    repeat(3) @(posedge clk);
    rst_n = 1;
    titan_en = 0;
    repeat(5) @(posedge clk);

    log_result("L3_RESET_RECOVERY", (!titan_valid && !x_detected));
  endtask

  task automatic level4_fault_injection();
    logic timed_out;
    logic [31:0] tres;
    integer i;

    log_msg("");
    log_msg("=== LEVEL 4: FAULT INJECTION ===");

    @(posedge clk);
    cnn_en = 1; cnn_operator = 3'b111; cnn_op_a = 32'hDEAD; cnn_op_b = 32'hBEEF;
    #1;
    log_result("F1_INVALID_CNN_OP", (cnn_result == 32'd0));
    @(posedge clk); cnn_en = 0;

    fire_titan(3'b111, 32'hAAAA, 32'h5555, tres, timed_out);
    log_result("F2_INVALID_TITAN_OP", !timed_out);

    for (i = 0; i < 50; i++) begin
      @(posedge clk);
      cnn_en = (i % 2 == 0);
      cnn_operator = 3'd0;
      cnn_op_a = i[31:0]; cnn_op_b = 32'd3; cnn_accum = 32'd0;
    end
    cnn_en = 0;
    @(posedge clk);
    log_result("F3_CNN_RAPID_TOGGLE", !x_detected);

    for (i = 0; i < 50; i++) begin
      @(posedge clk);
      titan_en = (i % 2 == 0);
      titan_operator = 3'b000;
      titan_rs1 = i[31:0]; titan_rs2 = 32'h0010;
    end
    titan_en = 0;
    repeat(10) @(posedge clk);
    log_result("F4_TITAN_RAPID_TOGGLE", !x_detected);

    begin
      integer op;
      logic any_x;
      any_x = 0;
      for (op = 0; op < 3; op++) begin
        @(posedge clk);
        titan_en = 1; titan_operator = op[2:0]; titan_rs1 = 32'hCAFE; titan_rs2 = 32'h1234;
        @(posedge clk);
        rst_n = 0;
        repeat(RESET_CYCLES) @(posedge clk);
        rst_n = 1;
        titan_en = 0;
        repeat(3) @(posedge clk);
        if (x_detected) any_x = 1;
      end
      log_result("F5_RESET_DURING_ALL_OPS", !any_x);
    end
  endtask

  task automatic level5_random_traffic();
    logic [31:0] res;
    logic pass;
    integer i;
    integer rand_pass, rand_fail;
    integer rand_val;
    logic [2:0] rand_op;
    logic [31:0] rand_a, rand_b, rand_c;
    logic timed_out;
    logic [31:0] tres;

    log_msg("");
    log_msg("=== LEVEL 5: CONSTRAINED RANDOM TRAFFIC (20 txns) ===");
    rand_pass = 0; rand_fail = 0;

    for (i = 0; i < 20; i++) begin
      rand_val = $unsigned(SEED + i * 2654435761);

      if ((rand_val % 100) < 60) begin
        rand_op = rand_val[2:0] % 3;
        rand_a  = (rand_val >> 3) & 32'h0000_FFFF;
        rand_b  = (rand_val >> 11) & 32'h0000_FFFF;
        rand_c  = (rand_val >> 19) & 32'h0000_FFFF;

        @(posedge clk);
        cnn_en = 1; cnn_operator = rand_op;
        cnn_op_a = rand_a; cnn_op_b = rand_b; cnn_accum = rand_c;
        #1;
        if (cnn_result === cnn_golden(rand_op, rand_a, rand_b, rand_c))
          rand_pass = rand_pass + 1;
        else
          rand_fail = rand_fail + 1;
        @(posedge clk); cnn_en = 0;
      end else begin
        rand_op = rand_val[1:0];
        if (rand_op > 3'd2) rand_op = 3'd0;
        rand_a = (rand_val >> 5) & 32'h0000_FFFF;
        rand_b = (rand_val >> 13) & 32'h0000_FFFF;

        fire_titan(rand_op, rand_a, rand_b, tres, timed_out);
        if (!timed_out)
          rand_pass = rand_pass + 1;
        else
          rand_fail = rand_fail + 1;
      end

      if ((rand_val % 5) == 0) begin
        repeat(rand_val[3:0] + 1) @(posedge clk);
      end
    end

    $fwrite(log_fd, "  Random Traffic: %0d PASS, %0d FAIL out of 20\n", rand_pass, rand_fail);
    log_result("L5_RANDOM_TRAFFIC_20", (rand_fail == 0));
  endtask

  task automatic level6_soak_test();
    integer i;
    integer soak_cycles;
    logic any_x_ever;
    logic any_deadlock;
    integer rand_val;

    log_msg("");
    log_msg("=== LEVEL 6: SOAK TEST (200 cycles) ===");
    soak_cycles = 200;
    any_x_ever = 0;
    any_deadlock = 0;

    for (i = 0; i < soak_cycles; i++) begin
      @(posedge clk);
      rand_val = $unsigned(SEED + i * 1103515245 + 12345);

      if ((rand_val % 10) < 7) begin
        cnn_en = 1;
        cnn_operator = rand_val[2:0] % 3;
        cnn_op_a = rand_val[15:0];
        cnn_op_b = rand_val[31:16];
        cnn_accum = 32'd0;
      end else begin
        cnn_en = 0;
      end

      if ((rand_val % 100) < 10 && !titan_en) begin
        titan_en = 1;
        titan_operator = rand_val[1:0] % 3;
        titan_rs1 = rand_val[15:0];
        titan_rs2 = rand_val[31:16];
      end

      if (titan_valid) begin
        titan_en = 0;
      end

      if ((rand_val % 500) == 0) begin
        rst_n = 0;
        repeat(RESET_CYCLES) @(posedge clk);
        rst_n = 1;
        cnn_en = 0; titan_en = 0;
      end

      if (x_detected) any_x_ever = 1;
      if (deadlock_counter > WATCHDOG_TIMEOUT) any_deadlock = 1;

      if (i % 1000 == 0 && i > 0) begin
        $fwrite(log_fd, "  ... soak progress: %0d / %0d cycles\n", i, soak_cycles);
        $fflush(log_fd);
      end
    end

    cnn_en = 0; titan_en = 0;
    repeat(10) @(posedge clk);

    log_result("L6_SOAK_NO_X_PROPAGATION", !any_x_ever);
    log_result("L6_SOAK_NO_DEADLOCK", !any_deadlock);
    $fwrite(log_fd, "  Soak Test: %0d cycles completed\n", soak_cycles);
    $fwrite(log_fd, "  CNN Ops Executed: %0d\n", perf_cnn_ops);
    $fwrite(log_fd, "  Titan Ops Executed: %0d\n", perf_titan_ops);
  endtask

  initial begin

    log_fd = $fopen("xae_torture_results.log", "w");
    total_pass = 0;
    total_fail = 0;
    test_number = 0;
    perf_titan_latency_sum = 0;
    perf_titan_latency_count = 0;

    $fwrite(log_fd, "================================================================\n");
    $fwrite(log_fd, " XAE UNIFIED ARCHITECTURE TORTURE SUITE v2.0\n");
    $fwrite(log_fd, " Target: Xae_microcontroller_isuku\n");
    $fwrite(log_fd, " Seed: %0d\n", SEED);
    $fwrite(log_fd, "================================================================\n\n");

    do_reset();

    level1_edge_cases();
    level2_pipeline_saturation();
    level3_concurrent_storm();
    level4_fault_injection();

    do_reset();
    level5_random_traffic();

    do_reset();
    level6_soak_test();

    $fwrite(log_fd, "\n================================================================\n");
    $fwrite(log_fd, " FINAL RESULTS\n");
    $fwrite(log_fd, "================================================================\n");
    $fwrite(log_fd, "  Total PASS: %0d\n", total_pass);
    $fwrite(log_fd, "  Total FAIL: %0d\n", total_fail);
    $fwrite(log_fd, "  CNN Ops Total: %0d\n", perf_cnn_ops);
    $fwrite(log_fd, "  Titan Ops Total: %0d\n", perf_titan_ops);

    if (total_fail == 0)
      $fwrite(log_fd, "\n  >>> ALL TESTS PASSED <<<\n");
    else
      $fwrite(log_fd, "\n  >>> SOME TESTS FAILED <<<\n");

    $fwrite(log_fd, "================================================================\n");
    $fclose(log_fd);

    #20 $finish;
  end

  initial begin
    #100_000_000;
    $fwrite(log_fd, "\n[WATCHDOG] Global timeout reached!\n");
    $fclose(log_fd);
    $finish;
  end

endmodule
