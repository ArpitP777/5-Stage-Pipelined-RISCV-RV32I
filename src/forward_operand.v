module forward_operand(
    input [4:0] rs,
    input [31:0] saved_data,
    input mem_enable,
    input [4:0] mem_rd,
    input [31:0] mem_data,
    input wb_enable,
    input [4:0] wb_rd,
    input [31:0] wb_data,
    output reg [31:0] operand
);
    always@(*) begin
        if(mem_enable && mem_rd == rs)    // if both equal then instruction in MEM is new producer
            operand = mem_data;
        else if (wb_enable && wb_rd == rs)
            operand = wb_data;
        else
            operand = saved_data;
    end
endmodule
