#include <Arduino.h>
#include <WiFi.h>
#include <PubSubClient.h>

/* ================= 1. CẤU HÌNH HỆ THỐNG ================= */
// Cấu hình mạng Wi-Fi
const char* WIFI_SSID     = "Vu Nguyen";
const char* WIFI_PASSWORD = "376376376";

// Cấu hình MQTT Broker công cộng HiveMQ (hoặc broker riêng của bạn)
const char* MQTT_SERVER   = "broker.hivemq.com";
const int   MQTT_PORT     = 1883;
const char* MQTT_TOPIC    = "pbl5/polarfire/telemetry";

// Cấu hình phần cứng UART2 trên ESP32-DevKitM-1
#define FPGA_UART_RX_PIN  4  // Nối vào chân E15 (MMUART_4_TXD của PolarFire)
#define FPGA_UART_TX_PIN  5  // Nối vào chân E14 (MMUART_4_RXD của PolarFire)
#define FPGA_BAUD_RATE    115200

// Kích thước bộ đệm lưu dòng JSON
#define JSON_BUF_SIZE     256
/* ======================================================== */

WiFiClient espClient;
PubSubClient mqttClient(espClient);

// Biến quản lý thời gian kết nối lại không gây đứng mạch (Non-blocking)
unsigned long lastReconnectAttempt = 0;

/* Kết nối Wi-Fi */
void connect_wifi() {
    delay(10);
    Serial.println();
    Serial.printf("[WIFI] Dang ket noi toi SSID: %s\n", WIFI_SSID);

    WiFi.mode(WIFI_STA);
    WiFi.begin(WIFI_SSID, WIFI_PASSWORD);

    int timeout_counter = 0;
    while (WiFi.status() != WL_CONNECTED && timeout_counter < 30) {
        delay(500);
        Serial.print(".");
        timeout_counter++;
    }

    if (WiFi.status() == WL_CONNECTED) {
        Serial.println("\n[WIFI] Ket noi thanh cong!");
        Serial.print("[WIFI] Dia chi IP ESP32: ");
        Serial.println(WiFi.localIP());
    } else {
        Serial.println("\n[WIFI] Ket noi that bai! Kiem tra lai SSID/Password.");
    }
}

/* Thử kết nối lại MQTT Broker */
bool reconnect_mqtt() {
    Serial.print("[MQTT] Dang ket noi toi Broker: ");
    Serial.println(MQTT_SERVER);

    // Tạo Client ID ngẫu nhiên để tránh xung đột phiên kết nối
    String clientId = "ESP32-PBL5-Gateway-" + String(random(0xFFFF), HEX);

    if (mqttClient.connect(clientId.c_str())) {
        Serial.println("[MQTT] Ket noi thanh cong!");
        return true;
    } else {
        Serial.printf("[MQTT] Ket noi that bai, ma loi rc = %d\n", mqttClient.state());
        return false;
    }
}

void setup() {
    // 1. Khởi tạo Serial giám sát (giao tiếp PC qua cổng USB Type-C/Micro)
    Serial.begin(115200);
    delay(1000);
    Serial.println("\n==========================================");
    Serial.println("  ESP32-DevKitM-1 Gateway - PBL5 Started  ");
    Serial.println("==========================================");

    // 2. Khởi tạo UART2 nhận dữ liệu từ PolarFire SoC
    // Chân RX=GPIO16, TX=GPIO17, 8-bit data, không parity, 1 stop bit
    Serial1.begin(FPGA_BAUD_RATE, SERIAL_8N1, FPGA_UART_RX_PIN, FPGA_UART_TX_PIN);
    Serial.printf("[UART1] Khoi tao thanh cong tai RX: GPIO%d, TX: GPIO%d\n",
                  FPGA_UART_RX_PIN, FPGA_UART_TX_PIN);

    // 3. Khởi tạo Wi-Fi và MQTT Client
    connect_wifi();
    mqttClient.setServer(MQTT_SERVER, MQTT_PORT);
    // Tăng kích thước buffer của PubSubClient (mặc định chỉ 128 bytes)
    mqttClient.setBufferSize(512);
}

void loop() {
    // 1. Kiểm tra và duy trì kết nối Wi-Fi
    if (WiFi.status() != WL_CONNECTED) {
        connect_wifi();
    }

    // 2. Quản lý kết nối MQTT Broker (thử lại mỗi 5 giây mà không làm treo vòng lặp)
    if (!mqttClient.connected()) {
        unsigned long now = millis();
        if (now - lastReconnectAttempt > 5000) {
            lastReconnectAttempt = now;
            if (reconnect_mqtt()) {
                lastReconnectAttempt = 0;
            }
        }
    } else {
        mqttClient.loop();
    }

    // 3. Đọc dữ liệu JSON từ PolarFire SoC gửi sang qua UART2
    if (Serial1.available() > 0) {
        // Đọc từng dòng kết thúc bằng '\n' từ lệnh snprintf trong u54_1.c
        String rxData = Serial1.readStringUntil('\n');
        rxData.trim(); // Xóa ký tự '\r' hoặc khoảng trắng đầu cuối

        // Kiểm tra tính toàn vẹn cơ bản của gói tin JSON
        if (rxData.startsWith("{") && rxData.endsWith("}")) {
            Serial.printf("[UART RX] -> %s\n", rxData.c_str());

            // Đẩy trực tiếp gói tin lên MQTT nếu kết nối đang sẵn sàng
            if (mqttClient.connected()) {
                bool pubResult = mqttClient.publish(MQTT_TOPIC, rxData.c_str());
                if (pubResult) {
                    Serial.println("[MQTT TX] -> Da publish thanh cong len Dashboard.");
                } else {
                    Serial.println("[MQTT ERROR] -> Publish that bai!");
                }
            } else {
                Serial.println("[MQTT WARN] -> Broker chua ket noi, bo qua ban tin.");
            }
        } else if (rxData.length() > 0) {
            // Hiển thị dữ liệu không đúng chuẩn JSON (nếu có log từ PolarFire)
            Serial.printf("[UART RAW] -> %s\n", rxData.c_str());
        }
    }
}