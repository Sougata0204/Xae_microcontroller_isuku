import xae_microcontroller_isuku_pkg::*;

module xae_microcontroller_isuku_titan_bridge (
    input  logic        clk_i,
    input  logic        rst_ni,

    input  logic        titan_en_i,
    input  logic [2:0]  titan_operator_i,
    input  logic [31:0] rs1_data_i,
    input  logic [31:0] rs2_data_i,

    output logic        titan_valid_o,
    output logic [31:0] titan_result_o,
    output logic        titan_ready_o
);

  logic [63:0] me_inst_in;
  logic        me_inst_valid;
  logic        me_inst_ready;
  logic        me_busy;
  logic        me_done;
  logic [16*32-1:0] me_res_out;
  logic             me_res_valid;

  matrix_engine_v3 #(
    .ENGINE_ID(0)
  ) me_inst (
    .clk          (clk_i),
    .rst_n        (rst_ni),
    .inst_in      (me_inst_in),
    .inst_valid   (me_inst_valid),
    .inst_ready   (me_inst_ready),
    .engine_busy  (me_busy),
    .engine_done  (me_done),
    .res_out_o    (me_res_out),
    .res_valid_o  (me_res_valid),
    .mem_addr     (io_paddr),
    .mem_rd_en    (io_psel && !io_pwrite),
    .mem_wr_en    (io_psel && io_pwrite),
    .mem_wr_data  ({8{io_pwdata}}),
    .mem_rd_data  ()
  );

  logic                   sm_valid;
  logic [15:0]            sm_vec_in  [0:3];
  logic [15:0]            sm_vec_out [0:3];
  logic                   sm_out_valid;

  softmax_unit_v3 #(
    .VEC_W(4),
    .DAT_W(16)
  ) sm_inst (
    .clk          (clk_i),
    .rst_n        (rst_ni),
    .sm_valid     (sm_valid),
    .vec_in       (sm_vec_in),
    .vec_out      (sm_vec_out),
    .out_valid    (sm_out_valid)
  );

  logic                   ln_valid;
  logic [15:0]            ln_vec_in  [0:3];
  logic [15:0]            ln_vec_out [0:3];
  logic                   ln_out_valid;
  logic [15:0]            ln_gamma_dummy [0:3];
  logic [15:0]            ln_beta_dummy  [0:3];

  generate
    genvar i;
    for (i=0; i<4; i++) begin : gen_dummies
      assign ln_gamma_dummy[i] = 16'h0100;
      assign ln_beta_dummy[i] = 16'h0000;
    end
  endgenerate

  layernorm_unit #(
    .VEC_W(4),
    .DAT_W(16)
  ) ln_inst (
    .clk          (clk_i),
    .rst_n        (rst_ni),
    .ln_valid     (ln_valid),
    .vec_in       (ln_vec_in),
    .gamma        (ln_gamma_dummy),
    .beta         (ln_beta_dummy),
    .vec_out      (ln_vec_out),
    .out_valid    (ln_out_valid)
  );

  logic [31:0] internal_result;
  logic        internal_valid;
  logic        internal_ready;

  always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) begin
      internal_valid <= 1'b0;
      internal_result <= 32'd0;

      me_inst_valid <= 1'b0;
      me_inst_in <= 64'd0;
      sm_valid <= 1'b0;
      ln_valid <= 1'b0;
    end else begin
      me_inst_valid <= 1'b0;
      sm_valid <= 1'b0;
      ln_valid <= 1'b0;
      internal_valid <= 1'b0;

      if (titan_en_i && internal_ready) begin
        case (titan_operator_i)
          TITAN_OP_MATMUL: begin
            me_inst_in <= {8'h10, rs1_data_i, rs2_data_i[15:0], 8'h01};
            me_inst_valid <= 1'b1;
            internal_result <= 32'h00000001;
            internal_valid <= 1'b1;
          end
          TITAN_OP_LAYERNORM: begin
            ln_vec_in[0] <= rs1_data_i[15:0];
            ln_valid <= 1'b1;
            internal_valid <= 1'b0;
          end
          TITAN_OP_SOFTMAX: begin
            sm_vec_in[0] <= rs2_data_i[15:0];
            sm_valid <= 1'b1;
            internal_valid <= 1'b0;
          end
          default: begin
            internal_result <= 32'd0;
            internal_valid <= 1'b1;
          end
        endcase
      end

      if (me_done) begin
        internal_result <= 32'h00000002;
        internal_valid <= 1'b1;
      end else if (me_res_valid) begin
        internal_result <= me_res_out[31:0] ^ me_res_out[63:32] ^
                           me_res_out[95:64] ^ me_res_out[127:96] ^
                           me_res_out[159:128] ^ me_res_out[191:160] ^
                           me_res_out[223:192] ^ me_res_out[255:224] ^
                           me_res_out[287:256] ^ me_res_out[319:288] ^
                           me_res_out[351:320] ^ me_res_out[383:352] ^
                           me_res_out[415:384] ^ me_res_out[447:416] ^
                           me_res_out[479:448] ^ me_res_out[511:480];
        internal_valid <= 1'b1;
      end else if (sm_out_valid) begin
        internal_result <= {16'd0, sm_vec_out[0]};
        internal_valid <= 1'b1;
      end else if (ln_out_valid) begin
        internal_result <= {16'd0, ln_vec_out[0]};
        internal_valid <= 1'b1;
      end
    end
  end

  assign internal_ready = me_inst_ready;

  assign titan_valid_o  = internal_valid;
  assign titan_result_o = internal_result;
  assign titan_ready_o  = internal_ready;

endmodule
