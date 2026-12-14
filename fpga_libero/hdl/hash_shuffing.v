
`timescale 1ns / 1ps

module hash_shuffling (
    input  wire        clk,
    input  wire        rst_n,

    input  wire [31:0] data_in,
    input  wire [31:0] seed,
    input  wire        data_valid,
    output wire        data_ready,

    output reg  [31:0] hash_out,
    output reg  [31:0] shuffled_data,
    output reg         result_valid,
    input  wire        result_ready,

    output wire        busy,
    output reg         done
);

    // =====================================================
    // FSM
    // =====================================================
    localparam [3:0]
        ST_IDLE       = 4'd0,
        ST_HASH_PRE   = 4'd1,
        ST_MUL1_SETUP = 4'd2,
        ST_MUL1_RUN   = 4'd3,
        ST_HASH_XOR13 = 4'd4,
        ST_MUL2_SETUP = 4'd5,
        ST_MUL2_RUN   = 4'd6,
        ST_HASH_FINAL = 4'd7,
        ST_SHUFFLE    = 4'd8;

    reg [3:0] state;

    reg [31:0] data_reg;
    reg [31:0] seed_reg;
    reg [31:0] h_reg;

    // Thanh ghi cho phep nhan shift-add
    reg [31:0] mul_acc;
    reg [31:0] mul_multiplicand;
    reg [31:0] mul_multiplier;
    reg [5:0]  mul_count;

    // Chi su dung mot bo cong 32 bit cho moi vong nhan
    wire [31:0] mul_sum;

    assign mul_sum = mul_acc + mul_multiplicand;

    assign busy = (state != ST_IDLE);

    assign data_ready =
        (state == ST_IDLE) &&
        ((!result_valid) || result_ready);


    // =====================================================
    // Ham xao tron 4 byte
    // Giu nguyen logic xao tron cua code ban dau
    // =====================================================
    function [31:0] shuffle32;
        input [31:0] data;
        input [31:0] h;

        reg [7:0] b0;
        reg [7:0] b1;
        reg [7:0] b2;
        reg [7:0] b3;
        reg [7:0] temp;

        begin
            b0 = data[7:0];
            b1 = data[15:8];
            b2 = data[23:16];
            b3 = data[31:24];

            if (h[0]) begin
                temp = b0;
                b0 = b1;
                b1 = temp;
            end

            if (h[1]) begin
                temp = b2;
                b2 = b3;
                b3 = temp;
            end

            if (h[2]) begin
                temp = b0;
                b0 = b2;
                b2 = temp;

                temp = b1;
                b1 = b3;
                b3 = temp;
            end

            if (h[3]) begin
                temp = b1;
                b1 = b2;
                b2 = temp;
            end

            shuffle32 = {b3, b2, b1, b0};
        end
    endfunction


    // =====================================================
    // Dieu khien va tinh toan hash
    // =====================================================
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state            <= ST_IDLE;

            data_reg         <= 32'd0;
            seed_reg         <= 32'd0;
            h_reg            <= 32'd0;

            mul_acc          <= 32'd0;
            mul_multiplicand <= 32'd0;
            mul_multiplier   <= 32'd0;
            mul_count        <= 6'd0;

            hash_out         <= 32'd0;
            shuffled_data    <= 32'd0;
            result_valid     <= 1'b0;
            done             <= 1'b0;
        end
        else begin
            done <= 1'b0;

            // Xac nhan ben nhan da lay ket qua
            if (result_valid && result_ready)
                result_valid <= 1'b0;

            case (state)

                // -----------------------------------------
                // Cho du lieu dau vao
                // -----------------------------------------
                ST_IDLE: begin
                    if (data_valid && data_ready) begin
                        data_reg <= data_in;
                        seed_reg <= seed;
                        state    <= ST_HASH_PRE;
                    end
                end

                // -----------------------------------------
                // h = data ^ seed ^ 9E3779B9
                // h = h ^ (h >> 16)
                // -----------------------------------------
                ST_HASH_PRE: begin
                    h_reg <=
                        (data_reg ^ seed_reg ^ 32'h9E3779B9) ^
                        ((data_reg ^ seed_reg ^ 32'h9E3779B9) >> 16);

                    state <= ST_MUL1_SETUP;
                end

                // -----------------------------------------
                // Chuan bi phep nhan thu nhat
                // h = h * 85EBCA6B (modulo 2^32)
                // -----------------------------------------
                ST_MUL1_SETUP: begin
                    mul_acc          <= 32'd0;
                    mul_multiplicand <= h_reg;
                    mul_multiplier   <= 32'h85EBCA6B;
                    mul_count        <= 6'd0;

                    state <= ST_MUL1_RUN;
                end

                // -----------------------------------------
                // Nhan shift-add: 32 vong
                // -----------------------------------------
                ST_MUL1_RUN: begin
                    if (mul_multiplier[0])
                        mul_acc <= mul_sum;

                    mul_multiplicand <=
                        {mul_multiplicand[30:0], 1'b0};

                    mul_multiplier <=
                        {1'b0, mul_multiplier[31:1]};

                    if (mul_count == 6'd31) begin
                        // Bao gom ca phep cong cua vong cuoi
                        if (mul_multiplier[0])
                            h_reg <= mul_sum;
                        else
                            h_reg <= mul_acc;

                        state <= ST_HASH_XOR13;
                    end
                    else begin
                        mul_count <= mul_count + 1'b1;
                    end
                end

                // -----------------------------------------
                // h = h ^ (h >> 13)
                // -----------------------------------------
                ST_HASH_XOR13: begin
                    h_reg <= h_reg ^ (h_reg >> 13);
                    state <= ST_MUL2_SETUP;
                end

                // -----------------------------------------
                // Chuan bi phep nhan thu hai
                // h = h * C2 (modulo 2^32)
                // -----------------------------------------
                ST_MUL2_SETUP: begin
                    mul_acc          <= 32'd0;
                    mul_multiplicand <= h_reg;
                    mul_multiplier   <= 32'hC2B2AE35;
                    mul_count        <= 6'd0;

                    state <= ST_MUL2_RUN;
                end

                // -----------------------------------------
                // Nhan shift-add: 32 vong
                // -----------------------------------------
                ST_MUL2_RUN: begin
                    if (mul_multiplier[0])
                        mul_acc <= mul_sum;

                    mul_multiplicand <=
                        {mul_multiplicand[30:0], 1'b0};

                    mul_multiplier <=
                        {1'b0, mul_multiplier[31:1]};

                    if (mul_count == 6'd31) begin
                        if (mul_multiplier[0])
                            h_reg <= mul_sum;
                        else
                            h_reg <= mul_acc;

                        state <= ST_HASH_FINAL;
                    end
                    else begin
                        mul_count <= mul_count + 1'b1;
                    end
                end

                // -----------------------------------------
                // hash = h ^ (h >> 16)
                // -----------------------------------------
                ST_HASH_FINAL: begin
                    hash_out <= h_reg ^ (h_reg >> 16);
                    state    <= ST_SHUFFLE;
                end

                // -----------------------------------------
                // Xao tron sau khi hash da duoc luu
                // -----------------------------------------
                ST_SHUFFLE: begin
                    shuffled_data <= shuffle32(data_reg, hash_out);

                    result_valid <= 1'b1;
                    done         <= 1'b1;

                    state <= ST_IDLE;
                end

                default: begin
                    state <= ST_IDLE;
                end

            endcase
        end
    end

endmodule
