#!/bin/bash
# Скрипт автоматичного резервного копіювання БД, конфігурацій та CSV файлів
set -euo pipefail

BACKUP_DIR="/backups/iot_system"
PROJECT_DIR="/opt/temp-n-hum-monitoring/server"
DB_NAME="iot_production"
DB_USER="bot_user"
TIMESTAMP=$(date +%Y%m%d_%H%M%S)
RETENTION_DAYS=7

mkdir -p "$BACKUP_DIR"

echo "[+] Початок резервного копіювання: $TIMESTAMP"

# 1. Дамп Бази Даних у кастомному бінарному форматі
DB_DUMP_FILE="$BACKUP_DIR/db_$TIMESTAMP.dump"
pg_dump -U $DB_USER -d $DB_NAME -F c -f "$DB_DUMP_FILE"

# 2. Архівація конфігурацій та локальних файлів (у т.ч. CSV)
CONFIG_ARCHIVE="$BACKUP_DIR/config_and_data_$TIMESTAMP.tar.gz"
tar -czf "$CONFIG_ARCHIVE" -C "$PROJECT_DIR".env -C /etc/nginx/sites-available iot-bot -C /etc/systemd/system iot-bot.service

# 3. Перевірка цілісності (генерація SHA256)
cd "$BACKUP_DIR"
sha256sum "db_$TIMESTAMP.dump" "config_and_data_$TIMESTAMP.tar.gz" > "checksums_$TIMESTAMP.txt"

# 4. Ротація старих бекапів (видалення архівів, старіших за RETENTION_DAYS)
find "$BACKUP_DIR" -type f -name "*.dump" -mtime +$RETENTION_DAYS -exec rm {} \;
find "$BACKUP_DIR" -type f -name "*.tar.gz" -mtime +$RETENTION_DAYS -exec rm {} \;
find "$BACKUP_DIR" -type f -name "checksums_*.txt" -mtime +$RETENTION_DAYS -exec rm {} \;

echo "[+] Резервне копіювання успішно завершено!"