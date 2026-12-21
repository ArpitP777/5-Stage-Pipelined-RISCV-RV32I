`timescale 1ns/1ps
`default_nettype none

module top(
    input clk,
    input rst
);
    localparam RESULT_LOAD = 2'b01;
    // IF/ID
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
    reg  mem_wb_valid;
    reg [31:0] mem_wb_instr, mem_wb_pc_plus4, mem_wb_imm;
    reg [31:0] mem_wb_alu_out, mem_wb_rd_data;
    reg [1:0] mem_wb_result_sel;
    reg  mem_wb_wr_reg;
    // feedback
    wire stall, redirect;
    wire [31:0] redirect_target;
    wire [31:0] wb_result, mem_forward_data;
    wire [4:0] wb_rd = mem_wb_instr[11:7];
    wire [4:0] mem_rd = ex_mem_instr[11:7];
    wire wb_write = !rst && mem_wb_valid && mem_wb_wr_reg && (wb_rd != 0);
    wire mem_forward = ex_mem_valid && ex_mem_wr_reg && (mem_rd != 0)
                              && (ex_mem_result_sel != RESULT_LOAD);
                              
    //1-IF fetch sequentially unless EX redirects or ID needs a stall
    wire [31:0] pc, instr;
    wire [31:0] pc_plus4 = pc + 32'd4;
    wire [31:0] pc_next = redirect ? redirect_target:stall ? pc : pc_plus4;
                          
    pc inst1(.clk(clk), .rst(rst), .pc_next(pc_next), .pc(pc));

    inst_mem inst2(.pc(pc), .inst(instr));

    always @(posedge clk) begin
        if (rst || redirect) begin
            if_id_valid <= 1'b0;
        end else if (!stall) begin
            if_id_valid <= 1'b1;
            if_id_pc <= pc;
            if_id_pc_plus4 <= pc_plus4;
            if_id_instr <= instr;
        end
    end
    
    //2-ID decode the saved instruction. register writes come from WB
    wire [4:0]  id_rs1 = if_id_instr[19:15];
    wire [4:0]  id_rs2 = if_id_instr[24:20];
    wire [31:0] id_rd1, id_rd2, id_imm;
    wire [3:0]  id_alu_ctrl;
    wire [2:0]  id_imm_sel;
    wire [1:0]  id_result_sel;
    wire        id_wr_reg, id_wr_mem, id_alu_sel, id_a_sel;
    wire        id_uses_rs1, id_uses_rs2, id_branch, id_jal, id_jalr;

    reg_mem inst3(
        .clk(clk), .rst(rst), .rs1(id_rs1), .rs2(id_rs2),
        .rd_1(id_rd1), .rd_2(id_rd2),
        .wr_reg(wb_write), .rd(wb_rd), .result(wb_result)
    );

    imm_gen inst4(.instr(if_id_instr), .imm_sel(id_imm_sel), .imm_out(id_imm));

    cu inst5(
        .opcode(if_id_instr[6:0]), .funct3(if_id_instr[14:12]),
        .funct7(if_id_instr[31:25]),
        .uses_rs1(id_uses_rs1), .uses_rs2(id_uses_rs2),
        .branch(id_branch), .jal(id_jal), .jalr(id_jalr),
        .alu_ctrl(id_alu_ctrl), .a_sel(id_a_sel), .alu_sel(id_alu_sel),
        .imm_sel(id_imm_sel), .result_sel(id_result_sel),
        .wr_reg(id_wr_reg), .wr_mem(id_wr_mem)
    );
    // a load in EX has only an address. hold PC and IF/ID for one cycle
    // and send an invalid slot to EX while the load proceeds to MEM
    wire [4:0] ex_rd = id_ex_instr[11:7];
    wire ex_load = id_ex_valid && id_ex_wr_reg && (id_ex_result_sel == RESULT_LOAD);
    assign stall = if_id_valid && ex_load && (ex_rd != 0) &&
                   ((id_uses_rs1 && id_rs1 == ex_rd) ||
                    (id_uses_rs2 && id_rs2 == ex_rd));
    // invalid slots may carry stale payloads. only valid bits need reset
    always @(posedge clk) begin
        id_ex_valid <= !rst && !redirect && !stall && if_id_valid;
        id_ex_instr <= if_id_instr;
        id_ex_pc <= if_id_pc;
        id_ex_pc_plus4 <= if_id_pc_plus4;
        id_ex_rd1 <= id_rd1;
        id_ex_rd2 <= id_rd2;
        id_ex_imm <= id_imm;
        id_ex_alu_ctrl <= id_alu_ctrl;
        id_ex_a_sel <= id_a_sel;
        id_ex_alu_sel <= id_alu_sel;
        id_ex_branch <= id_branch;
        id_ex_jal <= id_jal;
        id_ex_jalr <= id_jalr;
        id_ex_wr_reg <= id_wr_reg;
        id_ex_wr_mem <= id_wr_mem;
        id_ex_result_sel <= id_result_sel;
    end
    //3-EX forward before selecting PC/immediate so stores can use
    // forwarded rs2 as data while the ALU uses the offset for its address
    wire [31:0] ex_rs1_data, ex_rs2_data, ex_alu_a, ex_alu_b, ex_alu_out;
    wire ex_zero, ex_less;
    forward_operand forward_a(
        .rs(id_ex_instr[19:15]), .saved_data(id_ex_rd1),
        .mem_enable(mem_forward), .mem_rd(mem_rd), .mem_data(mem_forward_data),
        .wb_enable(wb_write), .wb_rd(wb_rd), .wb_data(wb_result),
        .operand(ex_rs1_data)
    );
    forward_operand forward_b(
        .rs(id_ex_instr[24:20]), .saved_data(id_ex_rd2),
        .mem_enable(mem_forward), .mem_rd(mem_rd), .mem_data(mem_forward_data),
        .wb_enable(wb_write), .wb_rd(wb_rd), .wb_data(wb_result),
        .operand(ex_rs2_data)
    );
    alu_a_mux alu_amux(
        .a_sel(id_ex_a_sel), .rd1(ex_rs1_data), .pc(id_ex_pc), .in_a(ex_alu_a)
    );
    alu_mux alumux(
        .alu_sel(id_ex_alu_sel), .rd2(ex_rs2_data), .imm_out(id_ex_imm),
        .in_alu(ex_alu_b)
    );
    alu inst6(
        .a(ex_alu_a), .b(ex_alu_b), .alu_ctrl(id_ex_alu_ctrl),
        .alu_out(ex_alu_out), .zero(ex_zero), .less(ex_less)
    );
    // signed/unsigned ordering is selected by the decoded SLT/SLTU op
    reg branch_taken;
    always @(*) begin
        case (id_ex_instr[14:12])
            3'b000: branch_taken = ex_zero;     // BEQ
            3'b001: branch_taken = !ex_zero;    // BNE
            3'b100, 3'b110: branch_taken = ex_less;  // BLT, BLTU
            3'b101, 3'b111: branch_taken = !ex_less; // BGE, BGEU
            default: branch_taken = 1'b0;
        endcase
    end
    assign redirect = id_ex_valid && (id_ex_jal || id_ex_jalr ||
                                      (id_ex_branch && branch_taken));
    assign redirect_target = id_ex_jalr ? {ex_alu_out[31:1], 1'b0}
                                        : id_ex_pc + id_ex_imm;
    // a redirect cancels IF and ID only. the jump itself must write its link
    always @(posedge clk) begin
        ex_mem_valid <= !rst && id_ex_valid;
        ex_mem_instr <= id_ex_instr;
        ex_mem_alu_out <= ex_alu_out;
        ex_mem_store_data <= ex_rs2_data;
        ex_mem_pc_plus4 <= id_ex_pc_plus4;
        ex_mem_imm <= id_ex_imm;
        ex_mem_result_sel <= id_ex_result_sel;
        ex_mem_wr_reg <= id_ex_wr_reg;
        ex_mem_wr_mem <= id_ex_wr_mem;
    end
    //4-MEM the memory size, address, data and enable belong to one slot
    wire [31:0] mem_rd_data;
    wire mem_write = !rst && ex_mem_valid && ex_mem_wr_mem;

    data_mem inst7(
        .clk(clk), .wr_mem(mem_write), .alu_out(ex_mem_alu_out),
        .wr_data(ex_mem_store_data), .funct3(ex_mem_instr[14:12]),
        .rd_data(mem_rd_data)
    );
    // only non-load results are eligible for EX/MEM forwarding
    result_mux mem_bypass_mux(
        .result_sel(ex_mem_result_sel), .alu_out(ex_mem_alu_out),
        .rd_data(32'd0), .pc_plus4(ex_mem_pc_plus4), .imm_out(ex_mem_imm),
        .result(mem_forward_data)
    );

    always @(posedge clk) begin
        mem_wb_valid <= !rst && ex_mem_valid;
        mem_wb_instr <= ex_mem_instr;
        mem_wb_alu_out <= ex_mem_alu_out;
        mem_wb_rd_data <= mem_rd_data;
        mem_wb_pc_plus4 <= ex_mem_pc_plus4;
        mem_wb_imm <= ex_mem_imm;
        mem_wb_result_sel <= ex_mem_result_sel;
        mem_wb_wr_reg <= ex_mem_wr_reg;
    end
    //5-WB the same value feeds the register file and both EX bypasses
    result_mux resultmux(
        .result_sel(mem_wb_result_sel), .alu_out(mem_wb_alu_out),
        .rd_data(mem_wb_rd_data), .pc_plus4(mem_wb_pc_plus4),
        .imm_out(mem_wb_imm), .result(wb_result)
    );

endmodule