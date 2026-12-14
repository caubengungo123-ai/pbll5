#include <stdio.h>
#include <string.h>
#include <stdint.h>
#include <stdbool.h>

/* PolarFire SoC HAL & Drivers */
#include "mss_hal.h"
#include "mss_plic.h"
#include "drivers/mss/mss_mmuart/mss_uart.h"
#include "drivers/mss/mss_i2c/mss_i2c.h"

/* Sensor, Security & AI Drivers */
#include "bmp280.h"
#include "aht10.h"
#include "fpga_crypto.h"
#include "edge_ai.h"  /* Đã thêm thư viện mạng Nơ-ron MLP */

#define UART_BAUDRATE       MSS_UART_115200_BAUD
#define SENSOR_READ_DELAY   20000000ULL

static void delay_cycles(uint64_t cycles) {
    volatile uint64_t count = 0U;
    while (count < cycles) {
        count++;
    }
}

static void uart_send_string(mss_uart_instance_t *uart, const char *str) {
    MSS_UART_polled_tx_string(uart, (const uint8_t *)str);
}

void u54_1(void) {
    char log_buffer[128];
    char esp_buffer[128];

    /* 1. BẬT CLOCK CHO CÁC NGOẠI VI (Tránh treo cứng phần cứng) */
        (void)mss_config_clk_rst(MSS_PERIPH_MMUART1, (uint8_t)MPFS_HAL_FIRST_HART, PERIPHERAL_ON);
        (void)mss_config_clk_rst(MSS_PERIPH_MMUART4, (uint8_t)MPFS_HAL_FIRST_HART, PERIPHERAL_ON);
        (void)mss_config_clk_rst(MSS_PERIPH_I2C0,     (uint8_t)MPFS_HAL_FIRST_HART, PERIPHERAL_ON);

        /* 2. CẤU HÌNH NGẮT PLIC CHO I2C_0 (Bắt buộc để thư viện I2C không bị kẹt) */
        PLIC_init();
        __enable_irq(); /* Bật ngắt toàn cục thay vì clear_csr */
        PLIC_SetPriority(I2C0_MAIN_PLIC, 2U);
        PLIC_EnableIRQ(I2C0_MAIN_PLIC);
    /* 1. Khởi tạo UART1 (Debug Console PC) */
    MSS_UART_init(&g_mss_uart1_lo,
                  UART_BAUDRATE,
                  MSS_UART_DATA_8_BITS | MSS_UART_NO_PARITY | MSS_UART_ONE_STOP_BIT);

    uart_send_string(&g_mss_uart1_lo, "\r\n==========================================\r\n");
    uart_send_string(&g_mss_uart1_lo, "   PolarFire SoC PBL5 - HART 1 STARTED    \r\n");
    uart_send_string(&g_mss_uart1_lo, "==========================================\r\n");

    /* 2. Khởi tạo UART4 (Giao tiếp ESP32 qua mikroBUS E14/E15) */
    MSS_UART_init(&g_mss_uart4_lo,
                  UART_BAUDRATE,
                  MSS_UART_DATA_8_BITS | MSS_UART_NO_PARITY | MSS_UART_ONE_STOP_BIT);
    uart_send_string(&g_mss_uart1_lo, "[INIT] MMUART_4 for ESP32 Initialized.\r\n");

    /* 3. Khởi tạo I2C_0 (Chân D11/D12 trên mikroBUS) */
    MSS_I2C_init(&g_mss_i2c0_lo, 0x00, MSS_I2C_PCLK_DIV_256);
    uart_send_string(&g_mss_uart1_lo, "[INIT] I2C_0 Bus Initialized.\r\n");

    /* 4. Khởi tạo Cảm biến BMP280 & AHT10 (Truyền instance I2C và địa chỉ) */
    if (bmp280_init(&g_mss_i2c0_lo, BMP280_I2C_ADDR)) {
        uart_send_string(&g_mss_uart1_lo, "[INIT] BMP280 Sensor Connected OK.\r\n");
    } else {
        uart_send_string(&g_mss_uart1_lo, "[WARN] BMP280 Sensor Not Detected!\r\n");
    }

    if (aht10_init(&g_mss_i2c0_lo, AHT10_I2C_ADDR)) {
        uart_send_string(&g_mss_uart1_lo, "[INIT] AHT10 Sensor Connected OK.\r\n");
    } else {
        uart_send_string(&g_mss_uart1_lo, "[WARN] AHT10 Sensor Not Detected!\r\n");
    }

    /* 5. Khởi tạo khối gia tốc phần cứng Crypto APB (Base 0x40000000) */
    fpga_crypto_init(0x40000000UL);
    uart_send_string(&g_mss_uart1_lo, "[INIT] FPGA Crypto Accelerator Mapped (0x40000000).\r\n");

    uart_send_string(&g_mss_uart1_lo, "[INIT] Edge AI (MLP Neural Network) Ready.\r\n");
    uart_send_string(&g_mss_uart1_lo, "[SYSTEM] Running Main Loop...\r\n\r\n");

    float temp_bmp = 0.0f;
    float temp_aht = 0.0f;
    float hum_val  = 0.0f;
    float press_val = 0.0f;
    uint32_t session_nonce = 0x1A2B3C4DUL;

    while (1) {
        /* Đọc dữ liệu từ BMP280 và AHT10 */
        (void)bmp280_read_data(&g_mss_i2c0_lo, &temp_bmp, &press_val);
        (void)aht10_read_data(&g_mss_i2c0_lo, &temp_aht, &hum_val);

        /* Ưu tiên lấy nhiệt độ trung bình hoặc từ BMP280 */
        float final_temp = (temp_aht != 0.0f) ? ((temp_bmp + temp_aht) * 0.5f) : temp_bmp;

        /* ---------- SỬ DỤNG EDGE AI TRÊN NHÂN U54 ---------- */
        /* AI chạy thuật toán Neural Network thay vì so sánh if-else */
        uint8_t anomaly = edge_ai_predict(final_temp, hum_val, press_val);
        /* --------------------------------------------------- */

        /* Đóng gói Plaintext 32-bit đưa vào FPGA Crypto */
        uint32_t raw_token = ((uint32_t)(final_temp * 10.0f) & 0xFFUL) |
                             (((uint32_t)hum_val & 0xFFUL) << 8) |
                             (((uint32_t)anomaly & 0x0FUL) << 16) |
                             ((session_nonce++ & 0xFFUL) << 24);

        uint32_t encrypted_token = fpga_crypto_encrypt(raw_token);

        /* Tách số float thành phần nguyên và phần thập phân (2 chữ số) để in được trên bare-metal */
                int t_int = (int)final_temp;
                int t_frac = (int)(final_temp * 100.0f) % 100;
                if (t_frac < 0) t_frac = -t_frac; // Bắt lỗi số âm

                int h_int = (int)hum_val;
                int h_frac = (int)(hum_val * 100.0f) % 100;

                int p_int = (int)press_val;
                int p_frac = (int)(press_val * 100.0f) % 100;

                /* Xuất log lên máy tính qua MMUART_1 (Thay %.2f bằng %d.%02d) */
                snprintf(log_buffer, sizeof(log_buffer),
                         "[DATA] Temp: %d.%02d C | Hum: %d.%02d %% | Press: %d.%02d hPa | Anomaly: 0x%02X | Token: 0x%08X\r\n",
                         t_int, t_frac, h_int, h_frac, p_int, p_frac,
                         (unsigned int)anomaly, (unsigned int)encrypted_token);
                uart_send_string(&g_mss_uart1_lo, log_buffer);

                /* Gửi JSON sang ESP32 qua MMUART_4 (Đã loại bỏ \n ở cuối và dùng %d.%02d) */
                snprintf(esp_buffer, sizeof(esp_buffer),
                         "{\"temp\":%d.%02d,\"hum\":%d.%02d,\"press\":%d.%02d,\"warn\":%u,\"sec\":\"%08X\"}",
                         t_int, t_frac, h_int, h_frac, p_int, p_frac,
                         (unsigned int)anomaly, (unsigned int)encrypted_token);
                uart_send_string(&g_mss_uart4_lo, esp_buffer);

                delay_cycles(SENSOR_READ_DELAY);
            }
        }
