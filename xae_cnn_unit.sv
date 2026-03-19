module xae_cnn_unit (
    input  logic        clk_i,
    input  logic        rst_ni,

    input  logic        en_i,
    input  logic [2:0]  operator_i,
    input  logic [31:0] op_a_i,
    input  logic [31:0] op_b_i,
    input  logic [31:0] accumulator_i,

    output logic [31:0] result_o,
    output logic        valid_o
);

    logic [31:0] mac_res;
    logic [31:0] relu_res;
    logic [31:0] max_res;

    assign mac_res = (op_a_i * op_b_i) + accumulator_i;

    assign relu_res = (op_a_i[31] == 1'b0) ? op_a_i : 32'h0;

    assign max_res = ($signed(op_a_i) > $signed(op_b_i)) ? op_a_i : op_b_i;

    always_comb begin
        result_o = 32'h0;
        valid_o  = en_i;
        if (en_i) begin
            case (operator_i)
                3'd0: result_o = mac_res;
                3'd1: result_o = relu_res;
                3'd2: result_o = max_res;
                default: result_o = 32'h0;
            endcase
        end
    end

endmodule
