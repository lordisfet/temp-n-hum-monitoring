#include <Arduino.h>
#include "DHT.h" 
#include <ArduinoJson.h>
#include <WiFi.h>
#include <HTTPClient.h>

#include "secrets.h"

#define MONITOR_SPEED 115200
#define DHTPIN 4
#define DHTTYPE DHT11

const char* ssid = SSID;
const char* password = PASSWORD;

DHT dht(DHTPIN, DHTTYPE);

unsigned long last_measure_time = 0; 
const unsigned long measure_interval = 2000;

void setup() {
  Serial.begin(MONITOR_SPEED);
  Serial.println("Монитор активен.");

  Serial.println("Подключение к Wi-Fi...");
  WiFi.begin(ssid, password);
   while (WiFi.status() != WL_CONNECTED) {
    delay(500);
    Serial.print(".");
  }
  Serial.println("Wi-Fi подключен.");

  dht.begin(); 
  Serial.println("Система готова. Ожидание данных...");
}

void loop() {
  if (WiFi.status() == WL_CONNECTED) {
    last_measure_time = millis();
    if (last_measure_time % measure_interval == 0)
    {
      float currentTemp = dht.readTemperature();
      float currentHumidity = dht.readHumidity();

      // 3. ПАКУЄМО В JSON (Формуємо "тіло" листа)
      StaticJsonDocument<200> doc;
      doc["temp"] = currentTemp;
      doc["humidity"] = currentHumidity;

      String jsonString;
      serializeJson(doc, jsonString);
      Serial.println(jsonString);

      // 4. ВІДПРАВЛЯЄМО HTTP POST ЗАПИТ НА СЕРВЕР (Твій ПК)
      HTTPClient http;
      http.begin(SERVER_URL); // Вказуємо URL сервера
      http.addHeader("Content-Type", "application/json"); // Кажемо серверу, що шлемо JSON

      Serial.println("Відправка даних: " + jsonString);
      int httpResponseCode = http.POST(jsonString); // Сама відправка тексту

      // Перевіряємо, чи сервер прийняв дані
      if (httpResponseCode > 0) {
        Serial.printf("✅ Сервер відповів кодом: %d\n", httpResponseCode);
      } else {
        Serial.printf("❌ Помилка відправки: %s\n", http.errorToString(httpResponseCode).c_str());
      }
    
      http.end(); // Звільняємо пам'ять
    }
  } else {
    Serial.println("❌ Втрачено підключення до Wi-Fi");
  }
}