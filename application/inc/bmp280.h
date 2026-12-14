#ifndef BMP280_H_
#define BMP280_H_

#include <stdint.h>
#include <stdbool.h>
#include "mss_hal.h"
#include "mss_plic.h"
#include "drivers/mss/mss_i2c/mss_i2c.h"

#ifdef __cplusplus
extern "C" {
#endif

/*
 * Địa chỉ I2C của BMP280:
 * - 0x76: nếu chân SDO nối GND
 * - 0x77: nếu chân SDO nối VDDIO (3.3V)
 */
#define BMP280_I2C_ADDR             0x76U
#define BMP280_I2C_ADDR_SDO_GND     0x76U
#define BMP280_I2C_ADDR_SDO_VDD     0x77U
#define BMP280_DEFAULT_I2C_ADDR     BMP280_I2C_ADDR_SDO_GND

/* Các thanh ghi quan trọng */
#define BMP280_REG_CHIP_ID          0xD0U
#define BMP280_REG_RESET            0xE0U
#define BMP280_REG_STATUS           0xF3U
#define BMP280_REG_CTRL_MEAS        0xF4U
#define BMP280_REG_CONFIG           0xF5U
#define BMP280_REG_PRESS_MSB        0xF7U
#define BMP280_REG_CALIB_START      0x88U

/* Giá trị kiểm tra Chip ID */
#define BMP280_CHIP_ID_VALUE        0x58U

/* Cấu hình hoạt động: Normal Mode, Oversampling x1 cho T và P */
#define BMP280_MODE_NORMAL          0x03U
#define BMP280_OSRS_T_X1            (0x01U << 5)
#define BMP280_OSRS_P_X1            (0x01U << 2)

/* Cấu trúc lưu tham số hiệu chuẩn (Calibration Data) */
typedef struct {
    uint16_t dig_T1;
    int16_t  dig_T2;
    int16_t  dig_T3;
    uint16_t dig_P1;
    int16_t  dig_P2;
    int16_t  dig_P3;
    int16_t  dig_P4;
    int16_t  dig_P5;
    int16_t  dig_P6;
    int16_t  dig_P7;
    int16_t  dig_P8;
    int16_t  dig_P9;
    int32_t  t_fine; /* Biến nội bộ dùng bù trừ nhiệt độ/áp suất */
} bmp280_calib_param_t;

/* Nguyên mẫu hàm giao tiếp cảm biến BMP280 */
bool bmp280_init(mss_i2c_instance_t *i2c_inst, uint8_t i2c_addr);
bool bmp280_read_data(mss_i2c_instance_t *i2c_inst, float *temperature, float *pressure);

#ifdef __cplusplus
}
#endif

#endif /* BMP280_H_ */
