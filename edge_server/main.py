import os
import csv
from datetime import datetime
from flask import Flask, request, jsonify
import requests
from dotenv import load_dotenv

# --- ВАЖЛИВИЙ ФІКС ДЛЯ .env ---
# Отримуємо абсолютний шлях до папки, де лежить цей main.py
BASE_DIR = os.path.dirname(os.path.abspath(__file__))
# Вказуємо точний шлях до файлу .env у цій же папці
ENV_PATH = os.path.join(BASE_DIR, ".env")

# Завантажуємо файл за точним шляхом
load_dotenv(ENV_PATH)
# ------------------------------

app = Flask(__name__)

BOT_TOKEN = os.getenv("BOT_TOKEN")
CHAT_ID = os.getenv("CHAT_ID")

# --- ОЧИЩЕННЯ ВІД НЕВИДИМИХ СИМВОЛІВ ---
if BOT_TOKEN:
    BOT_TOKEN = BOT_TOKEN.strip()
if CHAT_ID:
    CHAT_ID = str(CHAT_ID).strip()

# Додамо перевірку при запуску, щоб одразу бачити, чи знайшлися змінні
if not BOT_TOKEN or not CHAT_ID:
    print(f"❌ КРИТИЧНА ПОМИЛКА: Не вдалося завантажити BOT_TOKEN або CHAT_ID з {ENV_PATH}")
else:
    print("✅ Секретні ключі успішно завантажено!")

# Порогове значення з твоєї матриці безпеки
CRITICAL_TEMP = 30.0 

def send_telegram_alert(message):
    """Відправка повідомлення в ТГ (Test Case #4)"""
    if not BOT_TOKEN or not CHAT_ID:
        print("❌ Помилка: Не налаштовано BOT_TOKEN або CHAT_ID у файлі .env")
        return

    url = f"https://api.telegram.org/bot{BOT_TOKEN}/sendMessage"
    payload = {"chat_id": CHAT_ID, "text": message}
    
    try:
        response = requests.post(url, json=payload)
        response.raise_for_status() # Перевіряємо, чи немає помилок HTTP
        print("✅ Сповіщення успішно відправлено в Telegram!")
    except Exception as e:
        print(f"❌ Помилка відправки в Telegram: {e}")

@app.route('/api/sensor', methods=['POST'])
def receive_data():
    """Ендпоінт, який чекає дані від ESP32"""
    data = request.json
    if not data:
        return jsonify({"error": "No JSON payload"}), 400
        
    temp = data.get('temp')
    humidity = data.get('humidity')
    co2 = data.get('co2')
    
    print(f"[{datetime.now().strftime('%H:%M:%S')}] Отримано дані: Темп={temp}°C, Вологість={humidity}%, CO2={co2}ppm")

    # Вимога FR-4: Збереження історичних даних у БД (використовуємо CSV для MVP)
    # Якщо файлу немає, він створиться автоматично
    with open("database.csv", "a", newline='', encoding='utf-8') as f:
        writer = csv.writer(f)
        writer.writerow([datetime.now(), temp, humidity, co2])

    # Test Case 3: Аналіз на предмет порушення критичних значень
    if temp is not None and temp > CRITICAL_TEMP:
        alert_msg = (
            f"🚨 УВАГА! Critical situation!\n"
            f"Вузол: Node_1\n"
            f"Час: {datetime.now().strftime('%Y-%m-%d %H:%M:%S')}\n"
            f"Показник: Температура ({temp}°C)\n"
            f"Перевищення: на {round(temp - CRITICAL_TEMP, 1)}°C!"
        )
        send_telegram_alert(alert_msg)

    return jsonify({"status": "Data processed successfully"}), 200

if __name__ == '__main__':
    print("🚀 Сервер запущено. Чекаю дані від ESP32 на порту 8080...")
    # host='0.0.0.0' дозволяє приймати запити з локальної мережі
    app.run(host='0.0.0.0', port=8080)