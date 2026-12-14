#include "edge_ai.h"

/* Các tham số chuẩn hóa (Mean và Standard Deviation) */
static const float scaler_mean[3] = {31.0833f, 52.7500f, 985.5000f};
static const float scaler_scale[3] = {11.4634f, 27.8062f, 28.6952f};

/* Trọng số Lớp ẩn (Hidden Layer - 4 Nơ-ron) */
static const float W1[3][4] = {
    {-1.4455f, 1.8137f, 0.5944f, -0.1957f},
    {0.3059f, -1.6044f, -0.9291f, 0.2569f},
    {2.2173f, 0.4047f, -0.7133f, 4.5414f},
};
static const float B1[4] = {0.8857f, 0.4203f, -0.3606f, 1.9011f};

/* Trọng số Lớp đầu ra (Output Layer - 1 Nơ-ron) */
static const float W2[4] = {-3.3618f, 3.6150f, 1.8211f, -3.5702f};
static const float B2 = 7.9473f;

/* Hàm kích hoạt ReLU (Loại bỏ các giá trị âm) */
static inline float relu(float x) {
    return (x > 0.0f) ? x : 0.0f;
}

uint8_t edge_ai_predict(float temp, float hum, float press) {
    float x[3];
    float hidden[4] = {0};
    float output = 0.0f;
    int i, j;

    /* 1. Chuẩn hóa dữ liệu đầu vào (Z-score) */
    x[0] = (temp - scaler_mean[0]) / scaler_scale[0];
    x[1] = (hum - scaler_mean[1]) / scaler_scale[1];
    x[2] = (press - scaler_mean[2]) / scaler_scale[2];

    /* 2. Tính toán lớp ẩn (Input * W1 + B1) qua hàm kích hoạt ReLU */
    for (i = 0; i < 4; i++) {
        hidden[i] = B1[i];
        for (j = 0; j < 3; j++) {
            hidden[i] += x[j] * W1[j][i];
        }
        hidden[i] = relu(hidden[i]);
    }

    /* 3. Tính toán lớp đầu ra (Hidden * W2 + B2) */
    output = B2;
    for (i = 0; i < 4; i++) {
        output += hidden[i] * W2[i];
    }

    /* 4. Đánh giá kết quả (Logit > 0 tương đương xác suất > 50% có bất thường) */
    if (output > 0.0f) {
        return 1U; /* Phát hiện bất thường */
    } else {
        return 0U; /* Môi trường bình thường */
    }
}
