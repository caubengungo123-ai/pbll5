#include "bmp280.h"
#include <stddef.h>

static bmp280_calib_param_t s_calib_data;
static uint8_t s_i2c_addr = BMP280_I2C_ADDR;

/* Hàm phụ trợ ghi 1 byte thanh ghi qua MSS I2C */
static bool bmp280_write_reg(mss_i2c_instance_t *i2c_inst, uint8_t i2c_addr, uint8_t reg, uint8_t value) {
    uint8_t tx_buf[2];
    tx_buf[0] = reg;
    tx_buf[1] = value;

    MSS_I2C_write(i2c_inst, i2c_addr, tx_buf, sizeof(tx_buf), MSS_I2C_RELEASE_BUS);

    mss_i2c_status_t status = MSS_I2C_wait_complete(i2c_inst, 1000U);
    return (status == MSS_I2C_SUCCESS);
}

/* Hàm phụ trợ đọc burst nhiều bytes qua MSS I2C */
static bool bmp280_read_regs(mss_i2c_instance_t *i2c_inst, uint8_t i2c_addr, uint8_t reg, uint8_t *rx_buf, uint8_t len) {
    MSS_I2C_write_read(i2c_inst,
                       i2c_addr,
                       &reg, 1U,
                       rx_buf, len,
                       MSS_I2C_RELEASE_BUS);

    mss_i2c_status_t status = MSS_I2C_wait_complete(i2c_inst, 1000U);
    return (status == MSS_I2C_SUCCESS);
}

/* Đọc các thông số hiệu chuẩn từ thanh ghi 0x88 đến 0xA1 (24 bytes) */
static bool bmp280_read_calibration_params(mss_i2c_instance_t *i2c_inst, uint8_t i2c_addr) {
    uint8_t calib_buf[24];

    if (!bmp280_read_regs(i2c_inst, i2c_addr, BMP280_REG_CALIB_START, calib_buf, 24U)) {
        return false;
    }

    s_calib_data.dig_T1 = (uint16_t)(((uint16_t)calib_buf[1] << 8) | (uint16_t)calib_buf[0]);
    s_calib_data.dig_T2 = (int16_t)(((uint16_t)calib_buf[3] << 8) | (uint16_t)calib_buf[2]);
    s_calib_data.dig_T3 = (int16_t)(((uint16_t)calib_buf[5] << 8) | (uint16_t)calib_buf[4]);

    s_calib_data.dig_P1 = (uint16_t)(((uint16_t)calib_buf[7] << 8) | (uint16_t)calib_buf[6]);
    s_calib_data.dig_P2 = (int16_t)(((uint16_t)calib_buf[9] << 8) | (uint16_t)calib_buf[8]);
    s_calib_data.dig_P3 = (int16_t)(((uint16_t)calib_buf[11] << 8) | (uint16_t)calib_buf[10]);
    s_calib_data.dig_P4 = (int16_t)(((uint16_t)calib_buf[13] << 8) | (uint16_t)calib_buf[12]);
    s_calib_data.dig_P5 = (int16_t)(((uint16_t)calib_buf[15] << 8) | (uint16_t)calib_buf[14]);
    s_calib_data.dig_P6 = (int16_t)(((uint16_t)calib_buf[17] << 8) | (uint16_t)calib_buf[16]);
    s_calib_data.dig_P7 = (int16_t)(((uint16_t)calib_buf[19] << 8) | (uint16_t)calib_buf[18]);
    s_calib_data.dig_P8 = (int16_t)(((uint16_t)calib_buf[21] << 8) | (uint16_t)calib_buf[20]);
    s_calib_data.dig_P9 = (int16_t)(((uint16_t)calib_buf[23] << 8) | (uint16_t)calib_buf[22]);

    return true;
}

/* Hàm bù nhiệt độ trả về đơn vị 0.01 degC theo chuẩn datasheet Bosch */
static int32_t bmp280_compensate_T_int32(int32_t adc_T) {
    int32_t var1, var2, T;
    var1 = ((((adc_T >> 3) - ((int32_t)s_calib_data.dig_T1 << 1))) * ((int32_t)s_calib_data.dig_T2)) >> 11;
    var2 = (((((adc_T >> 4) - ((int32_t)s_calib_data.dig_T1)) * ((adc_T >> 4) - ((int32_t)s_calib_data.dig_T1))) >> 12) *
            ((int32_t)s_calib_data.dig_T3)) >> 14;
    s_calib_data.t_fine = var1 + var2;
    T = (s_calib_data.t_fine * 5 + 128) >> 8;
    return T;
}

/* Hàm bù áp suất trả về đơn vị Pascal (Q24.8) theo chuẩn datasheet Bosch */
static uint32_t bmp280_compensate_P_int64(int32_t adc_P) {
    int64_t var1, var2, p;
    var1 = ((int64_t)s_calib_data.t_fine) - 128000;
    var2 = var1 * var1 * (int64_t)s_calib_data.dig_P6;
    var2 = var2 + ((var1 * (int64_t)s_calib_data.dig_P5) << 17);
    var2 = var2 + (((int64_t)s_calib_data.dig_P4) << 35);
    var1 = ((var1 * var1 * (int64_t)s_calib_data.dig_P3) >> 8) + ((var1 * (int64_t)s_calib_data.dig_P2) << 12);
    var1 = (((((int64_t)1) << 47) + var1)) * ((int64_t)s_calib_data.dig_P1) >> 33;

    if (var1 == 0) {
        return 0U; /* Tránh lỗi chia cho 0 */
    }

    p = 1048576 - adc_P;
    p = (((p << 31) - var2) * 3125) / var1;
    var1 = (((int64_t)s_calib_data.dig_P9) * (p >> 13) * (p >> 13)) >> 25;
    var2 = (((int64_t)s_calib_data.dig_P8) * p) >> 19;
    p = ((p + var1 + var2) >> 8) + (((int64_t)s_calib_data.dig_P7) << 4);

    return (uint32_t)p;
}

bool bmp280_init(mss_i2c_instance_t *i2c_inst, uint8_t i2c_addr) {
    uint8_t chip_id = 0U;
    s_i2c_addr = i2c_addr;

    /* 1. Kiểm tra Chip ID (hỗ trợ cả 0x58 của BMP280 và 0x60 của BME280) */
    if (!bmp280_read_regs(i2c_inst, s_i2c_addr, BMP280_REG_CHIP_ID, &chip_id, 1U)) {
        return false;
    }
    if ((chip_id != BMP280_CHIP_ID_VALUE) && (chip_id != 0x60U)) {
        return false;
    }

    /* 2. Đọc bảng thông số hiệu chuẩn */
    if (!bmp280_read_calibration_params(i2c_inst, s_i2c_addr)) {
        return false;
    }

    /* 3. Cấu hình Filter và Standby time (config register: 0xF5) */
    if (!bmp280_write_reg(i2c_inst, s_i2c_addr, BMP280_REG_CONFIG, 0x00U)) {
        return false;
    }

    /* 4. Kích hoạt Normal Mode, Oversampling Temp x1, Press x1 (0xF4) */
    uint8_t ctrl_meas = BMP280_OSRS_T_X1 | BMP280_OSRS_P_X1 | BMP280_MODE_NORMAL;
    if (!bmp280_write_reg(i2c_inst, s_i2c_addr, BMP280_REG_CTRL_MEAS, ctrl_meas)) {
        return false;
    }

    return true;
}

bool bmp280_read_data(mss_i2c_instance_t *i2c_inst, float *temperature, float *pressure) {
    uint8_t raw_buf[6];

    /* Đọc liên tiếp 6 bytes từ thanh ghi 0xF7 */
    if (!bmp280_read_regs(i2c_inst, s_i2c_addr, BMP280_REG_PRESS_MSB, raw_buf, 6U)) {
        return false;
    }

    int32_t adc_P = (int32_t)((((uint32_t)raw_buf[0]) << 12) | (((uint32_t)raw_buf[1]) << 4) | (((uint32_t)raw_buf[2]) >> 4));
    int32_t adc_T = (int32_t)((((uint32_t)raw_buf[3]) << 12) | (((uint32_t)raw_buf[4]) << 4) | (((uint32_t)raw_buf[5]) >> 4));

    /* Tính nhiệt độ trước để cập nhật t_fine phục vụ tính áp suất */
    int32_t comp_T = bmp280_compensate_T_int32(adc_T);
    uint32_t comp_P = bmp280_compensate_P_int64(adc_P);

    if (temperature != NULL) {
        *temperature = (float)comp_T / 100.0f; /* Đổi sang độ C */
    }
    if (pressure != NULL) {
        *pressure = (float)comp_P / 256.0f / 100.0f; /* Đổi từ Pa (Q24.8) sang hPa */
    }

    return true;
}
