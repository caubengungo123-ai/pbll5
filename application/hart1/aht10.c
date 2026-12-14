#include "aht10.h"
#include <stddef.h>

static uint8_t s_aht10_addr = AHT10_I2C_ADDR;

/* Hàm delay thô (software loop) dùng cho bare-metal */
static void aht10_delay_ms(uint32_t ms) {
    volatile uint64_t count = (uint64_t)ms * 100000ULL;
    while (count--) {
        __asm__ volatile("nop");
    }
}

/* Đọc 1 byte trạng thái từ cảm biến */
static bool aht10_read_status(mss_i2c_instance_t *i2c_inst, uint8_t i2c_addr, uint8_t *status) {
    MSS_I2C_read(i2c_inst, i2c_addr, status, 1U, MSS_I2C_RELEASE_BUS);
    mss_i2c_status_t res = MSS_I2C_wait_complete(i2c_inst, 1000U);
    return (res == MSS_I2C_SUCCESS);
}

bool aht10_init(mss_i2c_instance_t *i2c_inst, uint8_t i2c_addr) {
    uint8_t status = 0U;
    s_aht10_addr = i2c_addr;

    /* 1. Chờ cảm biến ổn định nguồn sau khi khởi động (khoảng 40ms) */
    aht10_delay_ms(40U);

    /* 2. Gửi lệnh Soft Reset */
    uint8_t reset_cmd = AHT10_CMD_SOFT_RESET;
    MSS_I2C_write(i2c_inst, s_aht10_addr, &reset_cmd, 1U, MSS_I2C_RELEASE_BUS);
    (void)MSS_I2C_wait_complete(i2c_inst, 1000U);
    aht10_delay_ms(20U);

    /* 3. Đọc trạng thái kiểm tra bit Calibrated (bit 3) */
    if (!aht10_read_status(i2c_inst, s_aht10_addr, &status)) {
        return false;
    }

    /* Nếu bit 3 chưa được set, gửi lệnh hiệu chuẩn 0xE1 kèm 2 tham số 0x08, 0x00 */
    if ((status & AHT10_STATUS_CALIBRATED_MASK) == 0U) {
        uint8_t init_cmd[3] = {AHT10_CMD_INIT, 0x08U, 0x00U};
        MSS_I2C_write(i2c_inst, s_aht10_addr, init_cmd, sizeof(init_cmd), MSS_I2C_RELEASE_BUS);
        (void)MSS_I2C_wait_complete(i2c_inst, 1000U);
        aht10_delay_ms(20U);

        /* Đọc lại để xác nhận */
        if (!aht10_read_status(i2c_inst, s_aht10_addr, &status)) {
            return false;
        }
        if ((status & AHT10_STATUS_CALIBRATED_MASK) == 0U) {
            return false;
        }
    }

    return true;
}

bool aht10_read_data(mss_i2c_instance_t *i2c_inst, float *temperature, float *humidity) {
    /* 1. Gửi lệnh kích hoạt đo: 0xAC kèm tham số 0x33, 0x00 */
    uint8_t measure_cmd[3] = {AHT10_CMD_MEASURE, 0x33U, 0x00U};
    MSS_I2C_write(i2c_inst, s_aht10_addr, measure_cmd, sizeof(measure_cmd), MSS_I2C_RELEASE_BUS);
    if (MSS_I2C_wait_complete(i2c_inst, 1000U) != MSS_I2C_SUCCESS) {
        return false;
    }

    /* 2. Chờ cảm biến chuyển đổi dữ liệu (tối thiểu 75ms) */
    aht10_delay_ms(80U);

    /* 3. Đọc 6 bytes dữ liệu về */
    uint8_t rx_buf[6] = {0};
    MSS_I2C_read(i2c_inst, s_aht10_addr, rx_buf, sizeof(rx_buf), MSS_I2C_RELEASE_BUS);
    if (MSS_I2C_wait_complete(i2c_inst, 1000U) != MSS_I2C_SUCCESS) {
        return false;
    }

    /* 4. Kiểm tra bit Busy (bit 7) xem đã đo xong chưa */
    if ((rx_buf[0] & AHT10_STATUS_BUSY_MASK) != 0U) {
        return false;
    }

    /* 5. Tách và ghép 20-bit dữ liệu thô */
    uint32_t raw_hum = (((uint32_t)rx_buf[1] << 12) |
                        ((uint32_t)rx_buf[2] << 4)  |
                        ((uint32_t)rx_buf[3] >> 4)) & 0xFFFFFUL;

    uint32_t raw_temp = ((((uint32_t)rx_buf[3] & 0x0FUL) << 16) |
                         ((uint32_t)rx_buf[4] << 8)  |
                         ((uint32_t)rx_buf[5])) & 0xFFFFFUL;

    /* 6. Tính toán độ ẩm (%RH) và nhiệt độ (độ C) */
    if (humidity != NULL) {
        *humidity = ((float)raw_hum * 100.0f) / 1048576.0f;
    }

    if (temperature != NULL) {
        *temperature = (((float)raw_temp * 200.0f) / 1048576.0f) - 50.0f;
    }

    return true;
}
