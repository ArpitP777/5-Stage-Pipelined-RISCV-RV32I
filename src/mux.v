module alu_mux(
    input alu_sel,
    input [31:0] rd2,
    input [31:0] imm_out,
    output reg [31:0] in_alu
);

    always@(*) begin
        in_alu = alu_sel?(imm_out):(rd2);
    end

endmodule

module result_mux(
    input [1:0] result_sel,
    input [31:0] alu_out,
    input [31:0] rd_data,
    input [31:0] pc_plus4,
    input [31:0] imm_out,
    output reg [31:0] result
);
    always@(*) begin
        case (result_sel)
            2'b00: result = alu_out;    // r,i,alu,auipc
            2'b01: result = rd_data;    // load
            2'b10: result = pc_plus4;   // jal or jalr link address
            2'b11: result = imm_out;    // LUI
            default: result = alu_out;
        endcase
    end
endmodule

module alu_a_mux(
    input a_sel,
    input [31:0] rd1,
    input [31:0] pc,
    output reg [31:0] in_a
);
    always@(*) begin
        in_a = a_sel?pc:rd1;
    end
endmodule