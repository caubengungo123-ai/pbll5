///////////////////////////////////////////////////////////////////////////////////////////////////
// Company: <Name>
//
// File: pbl5_crypto_accel.v.v
// File history:
//      <Revision number>: <Date>: <Comments>
//      <Revision number>: <Date>: <Comments>
//      <Revision number>: <Date>: <Comments>
//
// Description: 
//
// <Description here>
//
// Targeted device: <Family::PolarFireSoC> <Die::MPFS095T> <Package::FCSG325>
// Author: <Name>
//
/////////////////////////////////////////////////////////////////////////////////////////////////// 

//`timescale <time_units> / <precision>


`timescale 1ns / 1ps

module pbl5_crypto_accel (
    input  wire        clk,
    input  wire        rst_n,

    // Lenh dieu khien
    input  wire        start,

    // Du lieu dau vao
    input  wire [31:0] plaintext_data,
    input  wire [31:0] seed,

    // Ket qua ma hoa
    output wire [31:0] ciphertext_data,

    // Ket qua hash va xao tron
    output wire [31:0] shuffled_data,
    output wire [31:0] hash_out,
    output wire        result_valid,
    input  wire        result_ready,

    // Trang thai accelerator
    output reg         busy,
    output wire        done,
    output wire        error
);

    // =================================================
    // 1. FSM dieu khien accelerator
    // =================================================

    localparam IDLE       = 3'd0;
    localparam WAIT_PLAIN = 3'd1;
    localparam WAIT_CIPHER = 3'd2;
    localparam WAIT_HASH  = 3'd3;

    reg [2:0] state;

    reg start_d;
    wire start_rise;

    reg [31:0] plaintext_reg;
    reg [31:0] seed_reg;

    reg chaos_start;
    reg encrypt_start;
    reg plaintext_valid_reg;

    reg start_error;

    assign start_rise = start & ~start_d;

    // =================================================
    // 2. Tin hieu noi bo
    // =================================================

    wire [31:0] keystream_data;
    wire        keystream_valid;
    wire        keystream_ready;

    wire        chaos_busy;
    wire        chaos_done;
    wire        chaos_error;

    wire        plaintext_ready;

    wire [31:0] ciphertext_internal;
    wire        ciphertext_valid;
    wire        ciphertext_ready;

    wire        encrypt_busy;
    wire        encrypt_done;
    wire        encrypt_error;

    wire        hash_busy;
    wire        hash_done;

    // =================================================
    // 3. Khoi sinh chaos keystream
    // =================================================

    chaos_keystream_gen u_chaos (
        .clk              (clk),
        .rst_n            (rst_n),

        .start            (chaos_start),
        .seed             (seed_reg),
        .word_count       (16'd1),

        .ready            (keystream_ready),

        .keystream_data   (keystream_data),
        .keystream_valid  (keystream_valid),
        .busy             (chaos_busy),
        .done             (chaos_done),
        .error            (chaos_error)
    );

    // =================================================
    // 4. Khoi ma hoa XOR
    // =================================================

    chaos_encrypt u_encrypt (
        .clk               (clk),
        .rst_n             (rst_n),

        .start             (encrypt_start),

        .plaintext_data    (plaintext_reg),
        .plaintext_valid   (plaintext_valid_reg),
        .plaintext_ready   (plaintext_ready),

        .keystream_data    (keystream_data),
        .keystream_valid   (keystream_valid),
        .keystream_ready   (keystream_ready),

        .ciphertext_data   (ciphertext_internal),
        .ciphertext_valid  (ciphertext_valid),
        .ciphertext_ready  (ciphertext_ready),

        .busy              (encrypt_busy),
        .done              (encrypt_done),
        .error             (encrypt_error)
    );

    assign ciphertext_data = ciphertext_internal;

    // =================================================
    // 5. Khoi hash va xao tron
    // =================================================

    hash_shuffling u_hash_shuffling (
        .clk           (clk),
        .rst_n         (rst_n),

        .data_in       (ciphertext_internal),
        .seed          (seed_reg),
        .data_valid    (ciphertext_valid),
        .data_ready    (ciphertext_ready),

        .hash_out      (hash_out),
        .shuffled_data (shuffled_data),
        .result_valid  (result_valid),
        .result_ready  (result_ready),

        .busy          (hash_busy),
        .done          (hash_done)
    );

    // Bao hoan tat khi khoi hash da tinh xong
    assign done = hash_done;

    // Bao loi khi start sai thoi diem hoac module con bao loi
    assign error = start_error | chaos_error | encrypt_error;

    // =================================================
    // 6. Bo dieu khien tong
    // =================================================

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state                <= IDLE;

            start_d              <= 1'b0;
            start_error          <= 1'b0;

            plaintext_reg        <= 32'd0;
            seed_reg             <= 32'd0;

            chaos_start          <= 1'b0;
            encrypt_start        <= 1'b0;
            plaintext_valid_reg  <= 1'b0;

            busy                 <= 1'b0;
        end
        else begin
            start_d     <= start;
            start_error <= 1'b0;

            // Cac lenh start chi duoc phat trong mot chu ky
            chaos_start   <= 1'b0;
            encrypt_start <= 1'b0;

            // Bao loi neu co lenh start khi dang xu ly
            if ((state != IDLE) && start_rise) begin
                start_error <= 1'b1;
            end

            case (state)

                // -------------------------------------
                // Cho lenh bat dau
                // -------------------------------------
                IDLE: begin
                    busy <= 1'b0;

                    if (start_rise) begin
                        if (!result_valid) begin
                            // Luu du lieu dau vao
                            plaintext_reg <= plaintext_data;
                            seed_reg      <= seed;

                            // Khoi dong hai module dau tien
                            chaos_start   <= 1'b1;
                            encrypt_start <= 1'b1;

                            plaintext_valid_reg <= 1'b1;

                            busy  <= 1'b1;
                            state <= WAIT_PLAIN;
                        end
                        else begin
                            // Ket qua truoc chua duoc lay
                            start_error <= 1'b1;
                        end
                    end
                end

                // -------------------------------------
                // Cho plaintext duoc chap nhan
                // -------------------------------------
                WAIT_PLAIN: begin
                    busy <= 1'b1;

                    if (plaintext_valid_reg && plaintext_ready) begin
                        plaintext_valid_reg <= 1'b0;
                        state <= WAIT_CIPHER;
                    end
                end

                // -------------------------------------
                // Cho ciphertext duoc chuyen sang hash
                // -------------------------------------
                WAIT_CIPHER: begin
                    busy <= 1'b1;

                    if (ciphertext_valid && ciphertext_ready) begin
                        state <= WAIT_HASH;
                    end
                end

                // -------------------------------------
                // Cho hash va xao tron hoan tat
                // -------------------------------------
                WAIT_HASH: begin
                    busy <= 1'b1;

                    if (hash_done) begin
                        busy  <= 1'b0;
                        state <= IDLE;
                    end
                end

                default: begin
                    state               <= IDLE;
                    busy                <= 1'b0;
                    plaintext_valid_reg <= 1'b0;
                    start_error         <= 1'b1;
                end

            endcase
        end
    end

endmodule


