#ifndef AHT10_H_
#define AHT10_H_

#include <stdint.h>
#include <stdbool.h>

#include "mss_hal.h"
#include "mss_plic.h"
#include "drivers/mss/mss_i2c/mss_i2c.h"

#ifdef __cplusplus
extern "C" {
#endif

/* Địa chỉ I2C 7-bit mặc định của AHT10 */
#define AHT10_I2C_ADDR                  0x38U

/* Tập lệnh điều khiển AHT10 theo datasheet */
#define AHT10_CMD_INIT                  0xE1U
#define AHT10_CMD_MEASURE               0xACU
#define AHT10_CMD_SOFT_RESET            0xBAU

/* Các bit trạng thái trong Status Byte */
#define AHT10_STATUS_BUSY_MASK          0x80U
#define AHT10_STATUS_CALIBRATED_MASK    0x08U

/* Nguyên mẫu hàm giao tiếp cảm biến AHT10 */
bool aht10_init(mss_i2c_instance_t *i2c_inst, uint8_t i2c_addr);
bool aht10_read_data(mss_i2c_instance_t *i2c_inst, float *temperature, float *humidity);

#ifdef __cplusplus
}
#endif

#endif /* AHT10_H_ */
