#ifndef EDGE_AI_H_
#define EDGE_AI_H_

#include <stdint.h>

/*
 * Hàm chạy suy luận mạng Nơ-ron (MLP) trực tiếp trên nhân U54.
 * Đầu vào: Nhiệt độ (°C), Độ ẩm (%), Áp suất (hPa)
 * Trả về: 1 (Bất thường / Nguy hiểm), 0 (Bình thường)
 */
uint8_t edge_ai_predict(float temp, float hum, float press);

#endif /* EDGE_AI_H_ */
