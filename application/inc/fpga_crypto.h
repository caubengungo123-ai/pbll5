#ifndef FPGA_CRYPTO_H_
#define FPGA_CRYPTO_H_

#include <stdint.h>
#include <stdbool.h>

/* Địa chỉ cơ sở APB của khối IP Crypto trên Fabric (FIC3) */
#define CRYPTO_BASE_ADDR        0x40000000UL

/* Các thanh ghi Offset chuẩn giao tiếp APB */
#define CRYPTO_REG_CTRL         0x00U
#define CRYPTO_REG_STATUS       0x04U
#define CRYPTO_REG_KEY          0x08U
#define CRYPTO_REG_DATA_IN      0x0CU
#define CRYPTO_REG_DATA_OUT     0x10U

/* Các bit điều khiển và trạng thái */
#define CRYPTO_CTRL_START       (1UL << 0)
#define CRYPTO_CTRL_RESET       (1UL << 1)
#define CRYPTO_STATUS_DONE      (1UL << 0)
#define CRYPTO_STATUS_BUSY      (1UL << 1)

/* Khai báo nguyên mẫu hàm */
void fpga_crypto_init(uintptr_t base_addr);
uint32_t fpga_crypto_encrypt(uint32_t plaintext);
bool fpga_crypto_encrypt_block(uint32_t plaintext, uint32_t key, uint32_t *ciphertext);

#endif /* FPGA_CRYPTO_H_ */
