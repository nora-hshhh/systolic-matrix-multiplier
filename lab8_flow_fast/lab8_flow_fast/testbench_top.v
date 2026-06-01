
`include "mem.v"
`include "accelerator.v"

module testbench_top(
    clk,
    comp_enb,
    done
);

parameter MATRIX_SIZE = 512;
parameter RESULT_WORDS = MATRIX_SIZE * MATRIX_SIZE / 2;

integer i, file1;
input clk;
input comp_enb;
output done;

wire [15:0] mem_addr;
wire [63:0] mem_data;
wire mem_read_enb;
wire mem_write_enb;
wire [16:0] res_addr;
wire [63:0] res_data;
wire busyb;
// initial
// begin
//     $dumpfile("wave.vcd");
//     $dumpvars(0);
// end

accelerator u_accelerator (
 .clk           (clk)
,.comp_enb      (comp_enb)
,.mem_addr      (mem_addr)
,.mem_data      (mem_data)
,.mem_read_enb  (mem_read_enb)
,.mem_write_enb (mem_write_enb)
,.res_addr      (res_addr)
,.res_data      (res_data)
,.busyb         (busyb)
,.done          (done)
);
defparam u_accelerator.MATRIX_SIZE = MATRIX_SIZE;

ram #(.DATA_WIDTH(64), .ADDR_WIDTH(16)) u_input_mem (
 .clk       (clk)
,.web       (~mem_read_enb)
,.address   (mem_addr)
,.d         ()
,.q         (mem_data)
,.cs        (1'b1)
);

ram #(.DATA_WIDTH(64), .ADDR_WIDTH(17)) u_res_mem (
 .clk       (clk)
,.web       (mem_write_enb)
,.address   (res_addr)
,.d         (res_data)
,.q         (),
.cs         (1'b1)
);

// %%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
initial begin
    $readmemh("input_mem.csv", u_input_mem.mem);
end

always @(posedge clk) begin
    if (done) begin
        file1=$fopen("result_mem.csv","w");
        for(i=0;i<RESULT_WORDS;i++)
            $fwrite( file1 , "%16h\n" , u_res_mem.mem[i]);
        $fclose(file1);
        $finish;
    end
end
endmodule
