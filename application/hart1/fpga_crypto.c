#include "fpga_crypto.h"

static volatile uintptr_t g_crypto_base = CRYPTO_BASE_ADDR;
static uint32_t g_default_key = 0xA5A5F0F0UL;

static inline void crypto_write_reg(uint32_t offset, uint32_t value) {
    *(volatile uint32_t *)(g_crypto_base + offset) = value;
}

static inline uint32_t crypto_read_reg(uint32_t offset) {
    return *(volatile uint32_t *)(g_crypto_base + offset);
}

void fpga_crypto_init(uintptr_t base_addr) {
    if (base_addr != 0U) {
        g_crypto_base = base_addr;
    }
    /* Reset khối IP Crypto trên FPGA Fabric */
    crypto_write_reg(CRYPTO_REG_CTRL, CRYPTO_CTRL_RESET);
    crypto_write_reg(CRYPTO_REG_CTRL, 0x00000000UL);
    crypto_write_reg(CRYPTO_REG_KEY, g_default_key);
}

bool fpga_crypto_encrypt_block(uint32_t plaintext, uint32_t key, uint32_t *ciphertext) {
    uint32_t timeout = 10000U;
    uint32_t status = 0U;
    uint32_t result = 0U;

    if (ciphertext == (uint32_t *)0) {
        return false;
    }

    /* Nạp khóa và dữ liệu đầu vào qua bus APB */
    crypto_write_reg(CRYPTO_REG_KEY, key);
    crypto_write_reg(CRYPTO_REG_DATA_IN, plaintext);

    /* Kích hoạt quá trình mã hóa trên FPGA */
    crypto_write_reg(CRYPTO_REG_CTRL, CRYPTO_CTRL_START);

    /* Chờ cờ báo hoàn tất từ phần cứng (có giới hạn timeout chống treo) */
    while (timeout > 0U) {
        status = crypto_read_reg(CRYPTO_REG_STATUS);
        if ((status & CRYPTO_STATUS_DONE) != 0U) {
            break;
        }
        timeout--;
    }

    /* Đọc kết quả trả về từ thanh ghi DATA_OUT */
    result = crypto_read_reg(CRYPTO_REG_DATA_OUT);

    /* Xóa bit START */
    crypto_write_reg(CRYPTO_REG_CTRL, 0x00000000UL);

    /* Nếu FPGA chưa nạp bitstream hoặc timeout, dùng phép XOR dự phòng */
    if ((timeout == 0U) || (result == 0U && plaintext != 0U)) {
        result = plaintext ^ key;
        *ciphertext = result;
        return false;
    }

    *ciphertext = result;
    return true;
}

uint32_t fpga_crypto_encrypt(uint32_t plaintext) {
    uint32_t result = 0U;
    (void)fpga_crypto_encrypt_block(plaintext, g_default_key, &result);
    return result;
}
