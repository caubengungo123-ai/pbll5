
`timescale 1ns / 1ps
 
module chaos_keystream_gen #(
    // Number of discarded iterations before the first output word (0..63).
    parameter [5:0] WARMUP_ROUNDS = 6'd40
) (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        start,
    input  wire [31:0] seed,
    input  wire [15:0] word_count,
    input  wire        ready,
 
    output reg  [31:0] keystream_data,
    output reg         keystream_valid,
    output reg         busy,
    output reg         done,
    output reg         error
);
 
    // R_Q30 represents 3.99 in Q2.30 format: round(3.99 * 2^30)
    localparam [31:0] R_Q30        = 32'd4284229878;
    localparam [31:0] DEFAULT_SEED = 32'h6D2B79F5;
 
    localparam [2:0] IDLE        = 3'd0;
    localparam [2:0] MUL1_SETUP  = 3'd1;
    localparam [2:0] MUL1_RUN    = 3'd2;
    localparam [2:0] MUL2_SETUP  = 3'd3;
    localparam [2:0] MUL2_RUN    = 3'd4;
    localparam [2:0] OUTPUT      = 3'd5;
    localparam [2:0] WAIT_OUTPUT = 3'd6;
 
    reg [2:0] state;
 
    reg [31:0] x_reg;
    reg [31:0] x_next_reg;
    reg [15:0] words_remaining;
    reg [5:0]  warmup_cnt;
 
    // Sequential shift-and-add multiplier registers.
    reg [63:0] mul_multiplicand;
    reg [63:0] mul_multiplier;
    reg [63:0] mul_accumulator;
    reg [5:0]  mul_count;
 
    reg [63:0] logistic_product_reg;
 
    // Combinational signals for one addition per clock cycle.
    wire [32:0] one_minus_x;
    wire [63:0] partial_product;
    wire [63:0] accum_next;
 
    assign one_minus_x =
        33'd4294967296 - {1'b0, x_reg};
 
    assign partial_product =
        mul_multiplier[0] ? mul_multiplicand : 64'd0;
 
    assign accum_next = mul_accumulator + partial_product;
 
    // Seed folding: top two bits become 01 or 10, so x lies in [0.25, 0.75).
    wire        fold_bit    = seed[31] ^ seed[30];
    wire [31:0] seed_folded = {fold_bit, ~fold_bit, seed[29:0]};
 
    // New logistic-map value (3.99 * 0.25 < 1, so it always fits in 32 bit).
    wire [31:0] x_new      = accum_next[61:30];
    wire [31:0] x_new_safe = (x_new == 32'd0) ? DEFAULT_SEED : x_new;
 
 
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state                 <= IDLE;
 
            x_reg                 <= DEFAULT_SEED;
            x_next_reg            <= 32'd0;
            words_remaining       <= 16'd0;
            warmup_cnt            <= 6'd0;
 
            mul_multiplicand      <= 64'd0;
            mul_multiplier        <= 64'd0;
            mul_accumulator       <= 64'd0;
            mul_count             <= 6'd0;
            logistic_product_reg  <= 64'd0;
 
            keystream_data        <= 32'd0;
            keystream_valid       <= 1'b0;
 
            busy                  <= 1'b0;
            done                  <= 1'b0;
            error                 <= 1'b0;
        end else begin
            // done and error are one-clock-cycle pulses.
            done  <= 1'b0;
            error <= 1'b0;
 
            // Start a new keystream generation session.
            if (start && !busy) begin
                x_reg      <= seed_folded;
                warmup_cnt <= WARMUP_ROUNDS;
 
                if (word_count == 16'd0)
                    words_remaining <= 16'd1;
                else
                    words_remaining <= word_count;
 
                keystream_valid <= 1'b0;
                mul_accumulator <= 64'd0;
                busy            <= 1'b1;
                state           <= MUL1_SETUP;
            end else begin
                // Reject a new start while the module is busy.
                if (start && busy)
                    error <= 1'b1;
 
                case (state)
 
                    IDLE: begin
                        busy <= 1'b0;
                    end
 
                    // First multiplication:
                    // x_reg * (1 - x_reg)
                    MUL1_SETUP: begin
                        mul_multiplicand <= {32'd0, x_reg};
                        mul_multiplier   <= {31'd0, one_minus_x};
                        mul_accumulator  <= 64'd0;
                        mul_count        <= 6'd0;
                        state            <= MUL1_RUN;
                    end
 
                    // 33 shift-and-add iterations.
                    MUL1_RUN: begin
                        mul_accumulator <= accum_next;
 
                        if (mul_count == 6'd32) begin
                            logistic_product_reg <= accum_next;
                            state <= MUL2_SETUP;
                        end else begin
                            mul_multiplicand <=
                                mul_multiplicand << 1;
 
                            mul_multiplier <=
                                mul_multiplier >> 1;
 
                            mul_count <= mul_count + 1'b1;
                        end
                    end
 
                    // Second multiplication:
                    // R_Q30 * (x * (1 - x))
                    MUL2_SETUP: begin
                        mul_multiplicand <= {32'd0, R_Q30};
 
                        mul_multiplier <=
                            {32'd0, logistic_product_reg[63:32]};
 
                        mul_accumulator <= 64'd0;
                        mul_count       <= 6'd0;
                        state           <= MUL2_RUN;
                    end
 
                    // 32 shift-and-add iterations.
                    MUL2_RUN: begin
                        mul_accumulator <= accum_next;
 
                        if (mul_count == 6'd31) begin
                            x_next_reg <= x_new_safe;
                            x_reg      <= x_new_safe;
 
                            if (warmup_cnt != 6'd0) begin
                                // Warm-up: iterate again, do not output yet.
                                warmup_cnt <= warmup_cnt - 1'b1;
                                state      <= MUL1_SETUP;
                            end else begin
                                state      <= OUTPUT;
                            end
                        end else begin
                            mul_multiplicand <=
                                mul_multiplicand << 1;
 
                            mul_multiplier <=
                                mul_multiplier >> 1;
 
                            mul_count <= mul_count + 1'b1;
                        end
                    end
 
                    // Register the mixed keystream word separately.
                    OUTPUT: begin
                        keystream_data <=
                            x_next_reg ^
                            {x_next_reg[18:0],
                             x_next_reg[31:19]};
 
                        keystream_valid <= 1'b1;
                        state <= WAIT_OUTPUT;
                    end
 
                    // Keep output stable until the receiver accepts it.
                    // Warm-up is NOT repeated between words of one session.
                    WAIT_OUTPUT: begin
                        if (keystream_valid && ready) begin
                            keystream_valid <= 1'b0;
 
                            if (words_remaining <= 16'd1) begin
                                words_remaining <= 16'd0;
                                busy            <= 1'b0;
                                done            <= 1'b1;
                                state           <= IDLE;
                            end else begin
                                words_remaining <=
                                    words_remaining - 16'd1;
 
                                state <= MUL1_SETUP;
                            end
                        end
                    end
 
                    default: begin
                        state           <= IDLE;
                        busy            <= 1'b0;
                        keystream_valid <= 1'b0;
                        error           <= 1'b1;
                    end
 
                endcase
            end
        end
    end
 endmodule
