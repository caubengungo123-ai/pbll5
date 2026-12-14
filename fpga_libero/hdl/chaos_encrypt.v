///////////////////////////////////////////////////////////////////////////////////////////////////
// Company: <Name>
//
// File: chaos_encrypt.v.v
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

module chaos_encrypt (
    input  wire        clk,
    input  wire        rst_n,

    // Dieu khien
    input  wire        start,

    // Du lieu dau vao
    input  wire [31:0] plaintext_data,
    input  wire        plaintext_valid,
    output wire        plaintext_ready,

    // Keystream tu chaos_keystream_gen
    input  wire [31:0] keystream_data,
    input  wire        keystream_valid,
    output wire        keystream_ready,

    // Du lieu da ma hoa
    output reg  [31:0] ciphertext_data,
    output reg         ciphertext_valid,
    input  wire        ciphertext_ready,

    // Trang thai
    output reg         busy,
    output reg         done,
    output reg         error
);

    // Trang thai FSM
    localparam IDLE      = 2'b00;
    localparam WAIT_DATA = 2'b01;
    localparam OUTPUT    = 2'b10;

    reg [1:0] state;

    reg start_d;
    wire start_rise;
    wire accept_pair;

    // Phat hien canh len cua start
    assign start_rise = start & ~start_d;

    // Chi nhan du lieu khi ca plaintext va keystream
    // deu hop le, dam bao hai tu du lieu duoc ghep dung cap.
    assign accept_pair =
        (state == WAIT_DATA) &&
        plaintext_valid &&
        keystream_valid;

    assign plaintext_ready = accept_pair;
    assign keystream_ready = accept_pair;

    // FSM dieu khien ma hoa
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state            <= IDLE;
            start_d          <= 1'b0;

            ciphertext_data  <= 32'd0;
            ciphertext_valid <= 1'b0;

            busy              <= 1'b0;
            done              <= 1'b0;
            error             <= 1'b0;
        end
        else begin
            start_d <= start;

            // Mac dinh done va error la xung 1 chu ky
            done  <= 1'b0;
            error <= 1'b0;

            case (state)

                // Cho lenh bat dau
                IDLE: begin
                    busy <= 1'b0;

                    if (start_rise) begin
                        busy   <= 1'b1;
                        state  <= WAIT_DATA;
                    end
                end

                // Cho du lieu goc va keystream
                WAIT_DATA: begin
                    busy <= 1'b1;

                    if (start_rise) begin
                        error <= 1'b1;
                    end

                    if (accept_pair) begin
                        // Ma hoa XOR 32 bit
                        ciphertext_data <=
                            plaintext_data ^ keystream_data;

                        ciphertext_valid <= 1'b1;
                        state             <= OUTPUT;
                    end
                end

                // Cho khoi nhan lay ket qua
                OUTPUT: begin
                    busy <= 1'b1;

                    if (start_rise) begin
                        error <= 1'b1;
                    end

                    if (ciphertext_valid && ciphertext_ready) begin
                        ciphertext_valid <= 1'b0;

                        busy  <= 1'b0;
                        done  <= 1'b1;
                        state <= IDLE;
                    end
                end

                default: begin
                    state            <= IDLE;
                    busy             <= 1'b0;
                    ciphertext_valid <= 1'b0;
                    error             <= 1'b1;
                end

            endcase
        end
    end

endmodule

