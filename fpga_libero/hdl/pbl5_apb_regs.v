///////////////////////////////////////////////////////////////////////////////////////////////////
// Company: <Name>
//
// File: pbl5_apb_regs.v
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

// =====================================================================
// pbl5_apb_regs.v  -  Revision 3
//
// Changes versus revision 2 (timing fix):
//   * PREADY and PSLVERR are now driven directly by flip-flops
//     (apb_wait, pslverr_reg). They no longer depend combinationally
//     on PSEL / PENABLE / PADDR, which removes the MSS -> fabric -> MSS
//     combinational loop through this module.
//   * Bus behaviour is unchanged: one wait state per transfer, and
//     PSLVERR is asserted in the same cycle as PREADY.
//   * PREADY is now low outside the ACCESS phase (allowed by APB3:
//     PREADY is only sampled in the ACCESS phase).
//
// Register map (offset from the CoreAPB3 slot base):
//   0x00 CONTROL     W   bit0 = START, bit1 = CLEAR (done/error/timeout)
//   0x04 STATUS      R   bit0 BUSY, bit1 DONE, bit2 ERROR, bit3 TIMEOUT
//   0x08 DATA_IN     RW
//   0x0C SEED        RW
//   0x10 CIPHERTEXT  R
//   0x14 SHUFFLED    R
//   0x18 HASH        R
//   0x1C TIMEOUT     RW  (PCLK cycles, 0 = disabled)
//   0x20 ERROR_CODE  R
//   0x24 CYCLE_COUNT R
// =====================================================================

module pbl5_apb_regs (
    // =============================================
    // APB SLAVE INTERFACE
    // =============================================
    input  wire        PCLK,
    input  wire        PRESETN,

    input  wire [31:0] PADDR,
    input  wire        PSEL,
    input  wire        PENABLE,
    input  wire        PWRITE,
    input  wire [31:0] PWDATA,

    output reg  [31:0] PRDATA,
    output wire        PREADY,
    output wire        PSLVERR
);

    // =============================================
    // 1. REGISTER ADDRESS MAP
    // =============================================

    localparam [11:0] REG_CONTROL      = 12'h000;
    localparam [11:0] REG_STATUS       = 12'h004;
    localparam [11:0] REG_DATA_IN      = 12'h008;
    localparam [11:0] REG_SEED         = 12'h00C;
    localparam [11:0] REG_CIPHERTEXT   = 12'h010;
    localparam [11:0] REG_SHUFFLED     = 12'h014;
    localparam [11:0] REG_HASH         = 12'h018;
    localparam [11:0] REG_TIMEOUT      = 12'h01C;
    localparam [11:0] REG_ERROR_CODE   = 12'h020;
    localparam [11:0] REG_CYCLE_COUNT  = 12'h024;

    // Error codes
    localparam [31:0] ERR_NONE       = 32'd0;
    localparam [31:0] ERR_ACCEL      = 32'd1;
    localparam [31:0] ERR_TIMEOUT    = 32'd2;
    localparam [31:0] ERR_START_BUSY = 32'd3;
    localparam [31:0] ERR_BAD_ADDR   = 32'd4;

    // =============================================
    // 2. APB CONTROL
    // =============================================

    wire [11:0] reg_addr;
    wire        apb_access;
    wire        apb_write;
    wire        addr_valid;

    reg         apb_wait;
    reg         pslverr_reg;
    reg  [31:0] prdata_hold;
    reg  [31:0] read_mux;

    assign reg_addr   = PADDR[11:0];
    assign apb_access = PSEL && PENABLE;

    // A write takes effect in the second ACCESS cycle (apb_wait = 1).
    assign apb_write  = apb_access && PWRITE && apb_wait;

    assign addr_valid =
        (reg_addr == REG_CONTROL)     ||
        (reg_addr == REG_STATUS)      ||
        (reg_addr == REG_DATA_IN)     ||
        (reg_addr == REG_SEED)        ||
        (reg_addr == REG_CIPHERTEXT)  ||
        (reg_addr == REG_SHUFFLED)    ||
        (reg_addr == REG_HASH)        ||
        (reg_addr == REG_TIMEOUT)     ||
        (reg_addr == REG_ERROR_CODE)  ||
        (reg_addr == REG_CYCLE_COUNT);

    // PREADY / PSLVERR come straight from flip-flops.
    // PREADY is high only in the second ACCESS cycle (one wait state).
    assign PREADY  = apb_wait;
    assign PSLVERR = pslverr_reg;

    // =============================================
    // 3. INTERNAL REGISTERS
    // =============================================

    reg [31:0] data_in_reg;
    reg [31:0] seed_reg;

    reg [31:0] ciphertext_reg;
    reg [31:0] shuffled_reg;
    reg [31:0] hash_reg;

    reg [31:0] timeout_limit_reg;
    reg [31:0] cycle_count_reg;
    reg [31:0] error_code_reg;

    reg done_flag;
    reg error_flag;
    reg timeout_flag;

    reg accel_start_pulse;
    reg accel_abort;

    wire accel_rst_n;
    wire accel_busy_status;

    // A timeout resets the accelerator for one clock interval.
    assign accel_rst_n = PRESETN & ~accel_abort;

    // Include the start pulse so a second START command
    // cannot be accepted before the accelerator begins.
    wire accel_busy;
    assign accel_busy_status = accel_busy | accel_start_pulse;

    // =============================================
    // 4. CRYPTO ACCELERATOR INTERFACE
    // =============================================

    wire [31:0] accel_ciphertext;
    wire [31:0] accel_shuffled;
    wire [31:0] accel_hash;

    wire accel_result_valid;
    wire accel_done;
    wire accel_error;

    pbl5_crypto_accel u_crypto_accel (
        .clk             (PCLK),
        .rst_n           (accel_rst_n),

        .start           (accel_start_pulse),

        .plaintext_data  (data_in_reg),
        .seed            (seed_reg),

        .ciphertext_data (accel_ciphertext),
        .shuffled_data   (accel_shuffled),
        .hash_out        (accel_hash),

        .result_valid    (accel_result_valid),
        .result_ready    (1'b1),

        .busy            (accel_busy),
        .done            (accel_done),
        .error           (accel_error)
    );

    // =============================================
    // 5. APB READ REGISTER
    // =============================================

    always @(*) begin
        read_mux = 32'd0;

        case (reg_addr)

            REG_CONTROL: begin
                read_mux = 32'd0;
            end

            REG_STATUS: begin
                read_mux = {
                    27'd0,
                    1'b0,               // bit 4: reserved
                    timeout_flag,       // bit 3
                    error_flag,         // bit 2
                    done_flag,          // bit 1
                    accel_busy_status   // bit 0
                };
            end

            REG_DATA_IN: begin
                read_mux = data_in_reg;
            end

            REG_SEED: begin
                read_mux = seed_reg;
            end

            REG_CIPHERTEXT: begin
                read_mux = ciphertext_reg;
            end

            REG_SHUFFLED: begin
                read_mux = shuffled_reg;
            end

            REG_HASH: begin
                read_mux = hash_reg;
            end

            REG_TIMEOUT: begin
                read_mux = timeout_limit_reg;
            end

            REG_ERROR_CODE: begin
                read_mux = error_code_reg;
            end

            REG_CYCLE_COUNT: begin
                read_mux = cycle_count_reg;
            end

            default: begin
                read_mux = 32'd0;
            end

        endcase
    end

    // =============================================
    // Return the registered read data to the APB master.
    // =============================================
    always @(*) begin
        PRDATA = prdata_hold;
    end

    // First ACCESS cycle : capture read data and address-check result,
    //                      start the wait state.
    // Second ACCESS cycle: PREADY (and PSLVERR if any) are high; the
    //                      transfer completes.
    always @(posedge PCLK or negedge PRESETN) begin
        if (!PRESETN) begin
            apb_wait    <= 1'b0;
            pslverr_reg <= 1'b0;
            prdata_hold <= 32'b0;
        end else if (!PSEL || !PENABLE) begin
            apb_wait    <= 1'b0;
            pslverr_reg <= 1'b0;
        end else if (!apb_wait) begin
            prdata_hold <= read_mux;
            pslverr_reg <= !addr_valid;
            apb_wait    <= 1'b1;
        end else begin
            apb_wait    <= 1'b0;
            pslverr_reg <= 1'b0;
        end
    end

    // =============================================
    // 6. APB WRITE, STATUS AND TIMEOUT
    // =============================================

    always @(posedge PCLK or negedge PRESETN) begin
        if (!PRESETN) begin
            data_in_reg       <= 32'd0;
            seed_reg          <= 32'h6D2B79F5;

            ciphertext_reg    <= 32'd0;
            shuffled_reg      <= 32'd0;
            hash_reg          <= 32'd0;

            timeout_limit_reg <= 32'd1000000;
            cycle_count_reg   <= 32'd0;
            error_code_reg    <= ERR_NONE;

            done_flag         <= 1'b0;
            error_flag        <= 1'b0;
            timeout_flag      <= 1'b0;

            accel_start_pulse <= 1'b0;
            accel_abort       <= 1'b0;
        end
        else begin

            // Default: start and abort are one-cycle pulses.
            accel_start_pulse <= 1'b0;
            accel_abort       <= 1'b0;

            // -----------------------------------------
            // APB WRITE TRANSACTION
            // -----------------------------------------

            if (apb_write && addr_valid) begin

                case (reg_addr)

                    // CONTROL:
                    // bit 0 = START
                    // bit 1 = CLEAR DONE / ERROR / TIMEOUT
                    REG_CONTROL: begin

                        if (PWDATA[1]) begin
                            done_flag      <= 1'b0;
                            error_flag     <= 1'b0;
                            timeout_flag   <= 1'b0;
                            error_code_reg <= ERR_NONE;
                        end

                        if (PWDATA[0]) begin

                            if (!accel_busy_status) begin
                                accel_start_pulse <= 1'b1;

                                done_flag       <= 1'b0;
                                error_flag      <= 1'b0;
                                timeout_flag    <= 1'b0;
                                error_code_reg  <= ERR_NONE;
                                cycle_count_reg <= 32'd0;
                            end
                            else begin
                                error_flag     <= 1'b1;
                                error_code_reg <= ERR_START_BUSY;
                            end

                        end
                    end

                    REG_DATA_IN: begin
                        data_in_reg <= PWDATA;
                    end

                    REG_SEED: begin
                        seed_reg <= PWDATA;
                    end

                    REG_TIMEOUT: begin
                        timeout_limit_reg <= PWDATA;
                    end

                    // Other registers are read-only.
                    default: begin
                    end

                endcase
            end

            // -----------------------------------------
            // ACCELERATOR COMPLETION
            // -----------------------------------------

            if (accel_done) begin
                ciphertext_reg <= accel_ciphertext;
                shuffled_reg   <= accel_shuffled;
                hash_reg       <= accel_hash;

                done_flag      <= 1'b1;
            end

            // -----------------------------------------
            // ACCELERATOR ERROR
            // -----------------------------------------

            if (accel_error) begin
                error_flag     <= 1'b1;
                error_code_reg <= ERR_ACCEL;
            end

            // -----------------------------------------
            // CYCLE COUNTER AND TIMEOUT
            // -----------------------------------------

            if (accel_busy) begin

                if (cycle_count_reg != 32'hFFFFFFFF) begin
                    cycle_count_reg <= cycle_count_reg + 1'b1;
                end

                // Timeout value of zero disables timeout.
                if ((timeout_limit_reg != 32'd0) &&
                    (cycle_count_reg >= timeout_limit_reg)) begin

                    timeout_flag   <= 1'b1;
                    error_flag     <= 1'b1;
                    error_code_reg <= ERR_TIMEOUT;

                    // Reset accelerator to abort a stalled job.
                    accel_abort <= 1'b1;
                end

            end

            // -----------------------------------------
            // INVALID APB ADDRESS
            // (pslverr_reg is high for exactly one cycle per bad transfer)
            // -----------------------------------------

            if (pslverr_reg) begin
                error_flag     <= 1'b1;
                error_code_reg <= ERR_BAD_ADDR;
            end

        end
    end

endmodule