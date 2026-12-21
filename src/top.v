`include "mux.v"
`timescale 1ns/1ps
`default_nettype none

module top(
    input clk,
    input rst
);
    localparam RESULT_LOAD = 2'b01;

    reg if_id_valid;
    reg [31:0] if_id_pc, if_id_pc_plus4, if_id_instr;

    // ID/EX
    reg id_ex_valid;
    reg [31:0] id_ex_pc, id_ex_pc_plus4, id_ex_instr;
    reg [31:0] id_ex_rd1, id_ex_rd2, id_ex_imm;
    reg [3:0] id_ex_alu_ctrl;
    reg [1:0] id_ex_result_sel;
    reg id_ex_a_sel, id_ex_alu_sel;
    reg id_ex_branch, id_ex_jal, id_ex_jalr;
    reg id_ex_wr_reg, id_ex_wr_mem;

    // EX/MEM
    reg ex_mem_valid;
    reg [31:0] ex_mem_instr, ex_mem_pc_plus4, ex_mem_imm;
    reg [31:0] ex_mem_alu_out, ex_mem_store_data;
    reg [1:0] ex_mem_result_sel;
    reg ex_mem_wr_reg, ex_mem_wr_mem;
    
    // MEM/WB
    reg mem_wb_valid;
    reg [31:0] mem_wb_instr, mem_wb_pc_plus4, mem_wb_imm;
    reg [31:0] mem_wb_alu_out, mem_wb_rd_data;
    reg [1:0] mem_wb_result_sel;
    reg mem_wb_wr_reg;

    // feedback
    wire stall, redirect;
    wire [31:0] redirect_target;
    wire [31:0] wb_result, mem_forward_data;
    wire [4:0] wb_rd = mem_wb_instr[11:7];
    wire [4:0] mem_rd = ex_mem_instr[11:7];
    wire wb_write = !rst && mem_wb_valid && mem_wb_wr_reg && (wb_rd != 0);
    wire mem_forward = ex_mem_valid && ex_mem_wr_reg && (mem_rd != 0) && (ex_mem_result_sel != RESULT_LOAD);

    //1. IF: fetch sequentially unless EX redirects or ID needs a stall
    wire [31:0] pc, instr;
    wire [31:0] pc_plus4 = pc + 32'd4;
    wire [31:0] pc_next = redirect ? redirect_target:tall ? pc:pc_plus4;

    pc inst1(.clk(clk), .rst(rst), .pc_next(pc_next), .pc(pc));

    inst_mem inst2(.pc(pc), .inst(instr));

    always@(posedge clk) begin
        if (rst||redirect) begin
            if_id_valid <= 1'b0;
        end else if (!stall) begin
            if_id_valid <= 1'b1;
            if_id_pc <= pc;
            if_id_pc_plus4 <= pc_plus4;
            if_id_instr <= instr;
        end
    end

    alu_a_mux alu_amux(
        .a_sel(a_sel),
        .rd1(rd1),
        .pc(pc),
        .in_a(alu_a)
    );

    alu_mux alumux(
        .alu_sel(alu_sel),
        .rd2(rd2),
        .imm_out(imm_out),
        .in_alu(alu_in)
    );

    result_mux resultmux(
        .result_sel(result_sel),
        .alu_out(alu_out),
        .rd_data(rd_data),
        .pc_plus4(pc_plus4),
        .imm_out(imm_out),
        .result(result)
    );

    pc inst1(
        .clk(clk),
        .pc_next(pc_next),
        .rst(rst),
        .pc(pc)
    );

    inst_mem inst2(
        .pc(pc),
        .inst(instr)
    );

    reg_mem inst3(
        .clk(clk),
        .rs1(rs1),
        .rs2(rs2),
        .rd_1(rd1),
        .rd_2(rd2),
        .wr_reg(wr_reg),
        .result(result),
        .rd(rd),
        .rst(rst)
    );

    imm_gen inst4(
        .instr(instr),
        .imm_sel(imm_sel),
        .imm_out(imm_out)
    );

    cu inst5(
        .a_sel(a_sel),
        .funct7(funct7),
        .funct3(funct3),
        .opcode(opcode),
        .pc_sel(pc_sel),
        .result_sel(result_sel),
        .wr_mem(wr_mem),
        .alu_ctrl(alu_ctrl),
        .alu_sel(alu_sel),
        .imm_sel(imm_sel),
        .wr_reg(wr_reg),
        .zero(zero),
        .less(less)
    );

    alu inst6(
        .a(alu_a),
        .b(alu_in),
        .alu_ctrl(alu_ctrl),
        .alu_out(alu_out),
        .zero(zero),
        .less(less)
    );

    data_mem inst7(
        .clk(clk),
        .wr_mem(wr_mem),
        .alu_out(alu_out),
        .wr_data(rd2),
        .funct3(funct3),
        .rd_data(rd_data)
    );

endmodule