#!/bin/bash
# Автоматизований реліз-скрипт для Production-середовища (Release Engineer / DevOps)
set -euo pipefail

# Конфігураційні змінні
PROJECT_DIR="/opt/temp-n-hum-monitoring"
BACKUP_DIR="/backups"
TIMESTAMP=$(date +%Y%m%d_%H%M%S)
DB_NAME="iot_production"
DB_USER="bot_user"
SERVICE_NAME="iot-bot"

echo "[========================================================]"
echo "[+] Ініціалізація процедури розгортання. Версія: $TIMESTAMP"
echo "[========================================================]"

# Перехід до робочого каталогу
cd $PROJECT_DIR

# 1. Захист даних: Створення дампу бази даних
echo "[+] Генерація резервної копії PostgreSQL..."
mkdir -p $BACKUP_DIR
pg_dump -U $DB_USER -d $DB_NAME -F c -f "$BACKUP_DIR/db_backup_$TIMESTAMP.dump"
echo "[i] Бекап успішно збережено: $BACKUP_DIR/db_backup_$TIMESTAMP.dump"

# 2. Зупинка сервісу для забезпечення цілісності файлів і БД
echo "[+] Зупинка системного демона $SERVICE_NAME..."
sudo systemctl stop $SERVICE_NAME

# 3. Оновлення кодової бази
echo "[+] Синхронізація вихідного коду (отримання стабільного стану)..."
git fetch origin
# Hard reset гарантує, що локальні не зафіксовані зміни будуть перезаписані стабільним кодом
git reset --hard origin/main

# 4. Оновлення середовища виконання та БД
echo "[+] Завантаження нових залежностей..."
source venv/bin/activate
pip install -r requirements.txt --upgrade

echo "[+] Виконання міграцій DDL..."
alembic upgrade head

# 5. Перезапуск сервісу
echo "[+] Ініціалізація та старт служби $SERVICE_NAME..."
sudo systemctl daemon-reload
sudo systemctl start $SERVICE_NAME

# 6. Валідація результату (Health Check)
echo "[+] Перевірка стану служби..."
sleep 3 # Очікування ініціалізації процесу
if systemctl is-active --quiet $SERVICE_NAME; then
    echo " Реліз завершено успішно. Служба перебуває у стані Active."
else
    echo " Критичний збій. Служба $SERVICE_NAME не змогла запуститися."
    echo "[i] Перевірте логи: sudo journalctl -u $SERVICE_NAME -n 50"
    echo "[!] Для відкату використовуйте команду pg_restore з бекапом: $BACKUP_DIR/db_backup_$TIMESTAMP.dump"
    exit 1
fi