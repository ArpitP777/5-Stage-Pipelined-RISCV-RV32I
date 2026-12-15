`timescale 1ns/1ps

module cu(
    input [6:0] funct7,
    input [2:0] funct3,
    input [6:0] opcode,

    output reg uses_rs1,
    output reg uses_rs2,
    output reg branch,
    output reg jal,
    output reg jalr,
    output reg [1:0] result_sel,
    output reg wr_mem,
    output reg [3:0] alu_ctrl,
    output reg alu_sel,
    output reg a_sel,
    output reg [2:0] imm_sel,
    output reg wr_reg
);

    localparam R = 7'b0110011;
    localparam I = 7'b0010011;
    localparam I_L = 7'b0000011;
    localparam JAL = 7'b1101111;
    localparam S = 7'b0100011;
    localparam B = 7'b1100011;
    localparam JALR = 7'b1100111;
    localparam LUI = 7'b0110111;
    localparam AUIPC = 7'b0010111;

    //alu controls
    localparam ADD = 4'b0000;
    localparam SUB = 4'b0001;
    localparam AND = 4'b0010;
    localparam OR  = 4'b0011;
    localparam XOR = 4'b0100;
    localparam SLL = 4'b0101;
    localparam SRL = 4'b0110;
    localparam SRA = 4'b0111;
    localparam SLT = 4'b1000;
    localparam SLTU = 4'b1001;

    always @(*) begin
        result_sel = 2'b00;
        wr_mem = 1'b0;
        alu_ctrl = ADD;
        alu_sel = 1'b0;
        imm_sel = 3'b000;
        wr_reg = 1'b0;
        a_sel = 1'b0;

        uses_rs1 = 1'b0;
        uses_rs2 = 1'b0;
        branch = 1'b0;
        jal = 1'b0;
        jalr = 1'b0;

        case(opcode)
            R: begin
                uses_rs1 = 1'b1;
                uses_rs2 = 1'b1;
                wr_reg = 1'b1;
                case (funct3)
                    3'b000: alu_ctrl = (funct7 == 7'b0000000)?ADD:SUB; // add / sub
                    3'b001: alu_ctrl = SLL;       // sll
                    3'b010: alu_ctrl = SLT;       // slt
                    3'b011: alu_ctrl = SLTU;      // sltu
                    3'b100: alu_ctrl = XOR;       // xor
                    3'b101: alu_ctrl = (funct7 == 7'b0000000)?SRL:SRA; // srl / sra
                    3'b110: alu_ctrl = OR;        // or
                    3'b111: alu_ctrl = AND;       // and
                    default: alu_ctrl = ADD;
                endcase
            end

            I: begin
                uses_rs1 = 1'b1;
                alu_sel = 1'b1;
                wr_reg = 1'b1;
                case (funct3)
                    3'b000: alu_ctrl = ADD;       // addi
                    3'b001: alu_ctrl = SLL;       // slli
                    3'b010: alu_ctrl = SLT;       // slti
                    3'b011: alu_ctrl = SLTU;      // sltiu
                    3'b100: alu_ctrl = XOR;       // xori
                    3'b101: alu_ctrl = (funct7 == 7'b0000000)?SRL:SRA; // srli / srai
                    3'b110: alu_ctrl = OR;        // ori
                    3'b111: alu_ctrl = AND;       // andi
                    default: alu_ctrl = ADD;
                endcase
            end

            I_L: begin // load
                uses_rs1 = 1'b1;
                result_sel = 2'b01;
                alu_sel = 1'b1;
                wr_reg = 1'b1;
                alu_ctrl = ADD;
            end

            JAL: begin // jal
                jal = 1'b1;
                imm_sel = 3'b011;
                alu_sel = 1'b1;
                wr_reg = 1'b1;
                result_sel = 2'b10;
            end

            S: begin // store
                uses_rs1 = 1'b1;
                uses_rs2 = 1'b1;
                wr_mem = 1'b1;
                alu_sel = 1'b1;
                imm_sel = 3'b001;
                alu_ctrl = ADD;
            end

            B: begin // EX resolves the comparison with forwarded operands.
                uses_rs1 = 1'b1;
                uses_rs2 = 1'b1;
                branch = 1'b1;
                imm_sel = 3'b010;
                case(funct3)
                    3'b000: alu_ctrl = SUB;   // beq
                    3'b001: alu_ctrl = SUB;   // bne
                    3'b100: alu_ctrl = SLT;   // blt
                    3'b101: alu_ctrl = SLT;   // bge
                    3'b110: alu_ctrl = SLTU;  // bltu
                    3'b111: alu_ctrl = SLTU;  // bgeu
                    default: alu_ctrl = SUB;
                endcase
            end

            JALR: begin // jalr
                uses_rs1 = 1'b1;
                jalr = 1'b1;
                alu_sel = 1'b1;
                wr_reg = 1'b1;
                result_sel = 2'b10;
            end

            LUI: begin
                result_sel = 2'b11;
                wr_reg = 1'b1;
                imm_sel = 3'b100;
            end

            AUIPC: begin
                imm_sel = 3'b100;
                a_sel = 1'b1;
                alu_sel = 1'b1;
                result_sel = 2'b00;
                wr_reg = 1'b1;
            end

        endcase
    end

endmodule