module accelerator (
    clk, comp_enb,
    mem_addr, mem_data,
    mem_read_enb, mem_write_enb,
    res_addr, res_data,
    busyb, done
);

    input clk;
    input comp_enb;
    output reg [15:0] mem_addr;
    input [63:0] mem_data;
    output reg mem_read_enb;
    output reg mem_write_enb;
    output reg [16:0] res_addr;
    output reg [63:0] res_data;
    output reg busyb;
    output reg done;

    parameter MATRIX_SIZE = 512;
    parameter WORDS_PER_ROW = MATRIX_SIZE / 8;
    parameter RESULT_PAIRS_PER_ROW = MATRIX_SIZE / 2;
    parameter B_BASE_ADDR = 16'h8000;
    /* verilator lint_off WIDTH */
    parameter [5:0] LAST_WORD = WORDS_PER_ROW - 1;
    parameter [7:0] LAST_PAIR = RESULT_PAIRS_PER_ROW - 1;
    parameter [7:0] LAST_QUAD_PAIR = RESULT_PAIRS_PER_ROW - 2;
    parameter [8:0] LAST_ROW = MATRIX_SIZE - 1;
    /* verilator lint_on WIDTH */

    parameter S_RST        = 4'd0;
    parameter S_SET_A_ADDR = 4'd1;
    parameter S_LATCH_A    = 4'd2;
    parameter S_MAC_B      = 4'd3;
    parameter S_WRITE0     = 4'd4;
    parameter S_WRITE1     = 4'd5;
    parameter S_NEXT       = 4'd6;
    parameter S_DONE       = 4'd7;

    reg [3:0] state;

    reg [8:0] row_i;
    reg [7:0] col_pair;
    reg [5:0] k_word;
    reg [2:0] lane;

    reg [63:0] a_word;
    reg signed [31:0] acc0;
    reg signed [31:0] acc1;
    reg signed [31:0] acc2;
    reg signed [31:0] acc3;

    wire [8:0] col0;
    wire [8:0] col1;
    wire [8:0] col2;
    wire [8:0] col3;
    wire [8:0] col_word;
    wire [2:0] col0_lane;
    wire [2:0] col1_lane;
    wire [2:0] col2_lane;
    wire [2:0] col3_lane;

    assign col0 = {col_pair, 1'b0};
    assign col1 = col0 + 9'd1;
    assign col2 = col0 + 9'd2;
    assign col3 = col0 + 9'd3;
    assign col_word = col0 >> 3;
    assign col0_lane = col0[2:0];
    assign col1_lane = col1[2:0];
    assign col2_lane = col2[2:0];
    assign col3_lane = col3[2:0];

    function [15:0] a_addr;
        input [8:0] row;
        input [5:0] word_index;
        reg [31:0] addr;
        begin
            addr = {23'b0, row} * WORDS_PER_ROW + {26'b0, word_index};
            a_addr = addr[15:0];
        end
    endfunction

    function [15:0] b_addr;
        input [5:0] word_index;
        input [2:0] byte_lane;
        input [8:0] col_word_index;
        reg [31:0] addr;
        begin
            addr = {16'b0, B_BASE_ADDR}
                + {23'b0, col_word_index} * MATRIX_SIZE
                + ({26'b0, word_index} * 8 + {29'b0, byte_lane});
            b_addr = addr[15:0];
        end
    endfunction

    function [16:0] c_addr;
        input [8:0] row;
        input [7:0] pair_index;
        reg [31:0] addr;
        begin
            addr = {23'b0, row} * RESULT_PAIRS_PER_ROW + {24'b0, pair_index};
            c_addr = addr[16:0];
        end
    endfunction

    function signed [7:0] byte_at;
        input [63:0] word;
        input [2:0] index;
        begin
            case (index)
                3'd0: byte_at = word[63:56];
                3'd1: byte_at = word[55:48];
                3'd2: byte_at = word[47:40];
                3'd3: byte_at = word[39:32];
                3'd4: byte_at = word[31:24];
                3'd5: byte_at = word[23:16];
                3'd6: byte_at = word[15:8];
                default: byte_at = word[7:0];
            endcase
        end
    endfunction

    function signed [31:0] product8;
        input signed [7:0] lhs;
        input signed [7:0] rhs;
        begin
            product8 = lhs * rhs;
        end
    endfunction

    always @ (posedge clk) begin
        if (comp_enb) begin
            state <= S_RST;
            row_i <= 0;
            col_pair <= 0;
            k_word <= 0;
            lane <= 0;
            a_word <= 0;
            acc0 <= 0;
            acc1 <= 0;
            acc2 <= 0;
            acc3 <= 0;
            mem_addr <= 0;
            mem_read_enb <= 0;
            mem_write_enb <= 1;
            res_addr <= 0;
            res_data <= 0;
        end
        else begin
            case (state)
                S_RST: begin
                    row_i <= 0;
                    col_pair <= 0;
                    k_word <= 0;
                    lane <= 0;
                    acc0 <= 0;
                    acc1 <= 0;
                    acc2 <= 0;
                    acc3 <= 0;
                    mem_read_enb <= 0;
                    mem_write_enb <= 1;
                    state <= S_SET_A_ADDR;
                end

                S_SET_A_ADDR: begin
                    mem_addr <= a_addr(row_i, k_word);
                    state <= S_LATCH_A;
                end

                S_LATCH_A: begin
                    a_word <= mem_data;
                    lane <= 0;
                    mem_addr <= b_addr(k_word, 3'd0, col_word);
                    state <= S_MAC_B;
                end

                S_MAC_B: begin
                    acc0 <= acc0 + product8(byte_at(a_word, lane), byte_at(mem_data, col0_lane));
                    acc1 <= acc1 + product8(byte_at(a_word, lane), byte_at(mem_data, col1_lane));
                    acc2 <= acc2 + product8(byte_at(a_word, lane), byte_at(mem_data, col2_lane));
                    acc3 <= acc3 + product8(byte_at(a_word, lane), byte_at(mem_data, col3_lane));

                    if (lane == 3'd7) begin
                        lane <= 0;
                        if (k_word == LAST_WORD) begin
                            k_word <= 0;
                            state <= S_WRITE0;
                        end
                        else begin
                            k_word <= k_word + 1'b1;
                            state <= S_SET_A_ADDR;
                        end
                    end
                    else begin
                        lane <= lane + 1'b1;
                        mem_addr <= b_addr(k_word, lane + 1'b1, col_word);
                    end
                end

                S_WRITE0: begin
                    mem_write_enb <= 0;
                    res_addr <= c_addr(row_i, col_pair);
                    res_data <= {acc0, acc1};
                    state <= S_WRITE1;
                end

                S_WRITE1: begin
                    mem_write_enb <= 0;
                    res_addr <= c_addr(row_i, col_pair + 8'd1);
                    res_data <= {acc2, acc3};
                    state <= S_NEXT;
                end

                S_NEXT: begin
                    mem_write_enb <= 1;
                    acc0 <= 0;
                    acc1 <= 0;
                    acc2 <= 0;
                    acc3 <= 0;

                    if (col_pair == LAST_QUAD_PAIR) begin
                        col_pair <= 0;
                        if (row_i == LAST_ROW) begin
                            state <= S_DONE;
                        end
                        else begin
                            row_i <= row_i + 1'b1;
                            state <= S_SET_A_ADDR;
                        end
                    end
                    else begin
                        col_pair <= col_pair + 8'd2;
                        state <= S_SET_A_ADDR;
                    end
                end

                default: begin
                    mem_write_enb <= 1;
                    state <= S_DONE;
                end
            endcase
        end
    end

    always @ (*) begin
        case (state)
            S_RST: begin
                busyb = 1;
                done = 0;
            end
            S_DONE: begin
                busyb = 0;
                done = 1;
            end
            default: begin
                busyb = 0;
                done = 0;
            end
        endcase
    end

endmodule
