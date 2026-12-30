#include <Arduino.h>
#include "board_options.h"

#if defined(ETGLASS_WIFI_SSID) && defined(ETGLASS_WIFI_PASSWORD)

#include <ESPmDNS.h>
#include <WiFi.h>
#include <esp_camera.h>
#include <esp_http_server.h>
#include <esp_timer.h>

namespace {
constexpr char snapshotPath[] = "/snapshot.jpg";

esp_err_t snapshot(httpd_req_t* request) {
  const int64_t requestedAt = esp_timer_get_time();
  for (int attempt = 0; attempt < 3; ++attempt) {
    camera_fb_t* frame = esp_camera_fb_get();
    if (frame == nullptr) break;
    const int64_t capturedAt =
        static_cast<int64_t>(frame->timestamp.tv_sec) * 1000000 + frame->timestamp.tv_usec;
    if (capturedAt >= requestedAt && frame->format == PIXFORMAT_JPEG && frame->len > 0 &&
        frame->len <= 5 * 1024 * 1024) {
      httpd_resp_set_type(request, "image/jpeg");
      httpd_resp_set_hdr(request, "Cache-Control", "no-store");
      const auto result = httpd_resp_send(
          request, reinterpret_cast<const char*>(frame->buf), frame->len);
      esp_camera_fb_return(frame);
      return result;
    }
    esp_camera_fb_return(frame);
  }
  httpd_resp_set_status(request, "503 Service Unavailable");
  httpd_resp_set_hdr(request, "Cache-Control", "no-store");
  return httpd_resp_sendstr(request, "A fresh image was unavailable.");
}

bool initCamera() {
  if (!psramFound()) {
    Serial.println("Camera needs working PSRAM");
    return false;
  }
  camera_config_t config{};
  // AI Thinker ESP32-CAM board header. The camera driver probes the sensor model.
  config.pin_pwdn = 32;
  config.pin_reset = -1;
  config.pin_xclk = 0;
  config.pin_sccb_sda = 26;
  config.pin_sccb_scl = 27;
  config.pin_d7 = 35;
  config.pin_d6 = 34;
  config.pin_d5 = 39;
  config.pin_d4 = 36;
  config.pin_d3 = 21;
  config.pin_d2 = 19;
  config.pin_d1 = 18;
  config.pin_d0 = 5;
  config.pin_vsync = 25;
  config.pin_href = 23;
  config.pin_pclk = 22;
  config.xclk_freq_hz = 20000000;
  config.ledc_timer = LEDC_TIMER_0;
  config.ledc_channel = LEDC_CHANNEL_0;
  config.pixel_format = PIXFORMAT_JPEG;
  config.frame_size = FRAMESIZE_VGA;
  config.jpeg_quality = 15;
  config.fb_count = 1;
  config.fb_location = CAMERA_FB_IN_PSRAM;
  config.grab_mode = CAMERA_GRAB_WHEN_EMPTY;
  const auto result = esp_camera_init(&config);
  if (result != ESP_OK) {
    Serial.printf("Camera probe failed (0x%x)\n", result);
    return false;
  }
  const sensor_t* sensor = esp_camera_sensor_get();
  if (sensor) Serial.printf("Camera sensor PID: 0x%x\n", sensor->id.PID);
  return true;
}

httpd_handle_t startHttp() {
  httpd_handle_t server = nullptr;
  httpd_config_t config = HTTPD_DEFAULT_CONFIG();
  config.core_id = 0;
  config.max_open_sockets = 3;
  config.recv_wait_timeout = 2;
  config.send_wait_timeout = 2;
  config.lru_purge_enable = true;
  if (httpd_start(&server, &config) != ESP_OK) return nullptr;
  httpd_uri_t endpoint{};
  endpoint.uri = snapshotPath;
  endpoint.method = HTTP_GET;
  endpoint.handler = snapshot;
  if (httpd_register_uri_handler(server, &endpoint) != ESP_OK) {
    httpd_stop(server);
    return nullptr;
  }
  return server;
}

bool isPrivateAddress(IPAddress address) {
  return address[0] == 10 ||
         (address[0] == 172 && address[1] >= 16 && address[1] <= 31) ||
         (address[0] == 192 && address[1] == 168);
}

void cameraTask(void*) {
  if (strlen(ETGLASS_WIFI_SSID) == 0 || strlen(ETGLASS_WIFI_PASSWORD) < 8) {
    Serial.println("Camera Wi-Fi requires a configured private WPA network");
    vTaskDelete(nullptr);
    return;
  }
  if (!initCamera()) {
    vTaskDelete(nullptr);
    return;
  }
  WiFi.persistent(false);
  WiFi.mode(WIFI_STA);
  WiFi.setAutoReconnect(true);
  WiFi.begin(ETGLASS_WIFI_SSID, ETGLASS_WIFI_PASSWORD);
  httpd_handle_t server = nullptr;
  bool advertised = false;
  for (;;) {
    const bool online = WiFi.status() == WL_CONNECTED && isPrivateAddress(WiFi.localIP());
    if (online && server == nullptr) {
      server = startHttp();
      if (server) {
        Serial.printf("Camera: http://%s%s\n", WiFi.localIP().toString().c_str(), snapshotPath);
        char hostname[24];
        snprintf(hostname, sizeof(hostname), "etglass-%06llx",
                 static_cast<unsigned long long>(ESP.getEfuseMac() & 0xffffff));
        advertised = MDNS.begin(hostname);
        if (advertised) MDNS.addService("etglass", "tcp", 80);
      }
    } else if (!online && server != nullptr) {
      if (advertised) MDNS.end();
      advertised = false;
      httpd_stop(server);
      server = nullptr;
    }
    vTaskDelay(pdMS_TO_TICKS(1000));
  }
}
}  // namespace

void startCameraTask() {
  if (xTaskCreatePinnedToCore(cameraTask, "wifi-camera", 6144, nullptr, 1, nullptr, 0) != pdPASS) {
    Serial.println("ET-SmartGlass could not start the Wi-Fi camera");
  }
}

#else

void startCameraTask() {
  Serial.println("Wi-Fi camera disabled in this build");
}

#endif
