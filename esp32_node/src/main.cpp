#include <Arduino.h>
#include "DHT.h" // Стандартная библиотека от Adafruit

#define MONITOR_SPEED 115200
#define DHTPIN 4
#define DHTTYPE DHT11 // Указываем тип датчика

// Создаем объект датчика
DHT dht(DHTPIN, DHTTYPE);

// Переменные для неблокирующего таймера (замена Ticker)
unsigned long last_measure_time = 0;
const unsigned long measure_interval = 2000; // 2 секунды

void setup() {
  Serial.begin(MONITOR_SPEED);
  
  // Запускаем датчик
  dht.begin(); 
  Serial.println("Система готова. Ожидание данных...");
}

void loop() {
  unsigned long current_time = millis();

  // Наш безопасный таймер в основном цикле
  if (current_time - last_measure_time >= measure_interval) {
    last_measure_time = current_time; // Сбрасываем таймер

    // Чтение температуры и влажности (занимает около 250 мс)
    float humidity = dht.readHumidity();
    float temperature = dht.readTemperature();

    // Проверяем, удачно ли прошло чтение (isnan - Is Not a Number)
    if (isnan(humidity) || isnan(temperature)) {
      Serial.println("Ошибка чтения датчика DHT11!");
      return; // Выходим из условия, попробуем в следующий раз
    }

    // Безопасно печатаем данные в основном потоке
    Serial.printf("Temperature: %.1f °C, Humidity: %.1f %%\n", temperature, humidity);
  }
  
  // Здесь может быть другой код! 
  // Например, опрос кнопок, и он не будет тормозить!
}