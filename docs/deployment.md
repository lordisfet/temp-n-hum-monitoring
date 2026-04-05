1. Вимоги до апаратного забезпеченняПрагматичний аналіз інфраструктури MVP показує, що система обслуговує один (або декілька) датчиків DHT11, які генерують мінімальний потік даних (кілька байтів на хвилину). Telegram-бот також не потребує значних обчислювальних потужностей для маршрутизації JSON-повідомлень. Оверпровіжинінг (Overprovisioning — надмірне виділення ресурсів) на етапі MVP є неефективним використанням бюджету.Архітектура: x86_64 або ARM64 (більшість хмарних провайдерів, таких як AWS або Hetzner, пропонують ефективні ARM-інстанси за нижчою ціною).Мінімальні вимоги до CPU: 1 vCPU. Обробка текстової телеметрії та маршрутизація команд не є CPU-інтенсивними задачами.Пам'ять (RAM): 1 GB (Бажано 2 GB). Основний споживач пам'яті — PostgreSQL. Хоча база даних може працювати і на 512 MB, 1 GB є мінімальним комфортним порогом для спільного розміщення Application Server, Nginx та PostgreSQL на одному сервері без ризику виклику OOM Killer (Out-of-Memory).Дисковий простір: 15-20 GB SSD. Основний об'єм займатиме ОС (Ubuntu) та база даних часових рядів (Time-Series). Завдяки малій частоті опитування (наприклад, 1 запис на хвилину), обсяг даних зростатиме дуже повільно.2. Необхідне програмне забезпеченняСервер повинен бути очищений від будь-яких утиліт для розробки (наприклад, дебагерів або віконних систем). Встановлюється лише мінімальний необхідний стек:ОС: Ubuntu 22.04 LTS Server (через її стабільність та довгострокову підтримку).База даних: PostgreSQL 14+ (для надійного зберігання транзакцій та історичних даних).Web-сервер: Nginx (виконує виключну роль Reverse Proxy та забезпечує термінацію TLS).Менеджер процесів: systemd (нативний стандарт для ініціалізації та управління демонами в Linux).Безпека: ufw (Uncomplicated Firewall) та утиліта certbot для отримання безкоштовних SSL/TLS сертифікатів від Let's Encrypt.3. Налаштування мережі та брандмауераВектор атаки на IoT-системи часто лежить у відкритих портах баз даних або несанкціонованому доступі до API. Брандмауер UFW налаштовується за принципом "заборонити все за замовчуванням, дозволити лише необхідне".Bash# Встановлення політик за замовчуванням
sudo ufw default deny incoming
sudo ufw default allow outgoing

# Дозвіл для SSH-доступу адміністратора (наполегливо рекомендується змінити стандартний порт 22)
sudo ufw allow ssh
# Дозвіл HTTP для проходження валідації Let's Encrypt та виконання редиректу
sudo ufw allow http
# Дозвіл HTTPS для прийому Webhook від серверів Telegram
sudo ufw allow https

# Активація брандмауера
sudo ufw enable
Зверніть увагу: порт 5432 (PostgreSQL) залишається закритим для зовнішнього світу. Взаємодія з базою даних можлива лише зсередини сервера (localhost).4. Налаштування СУБД (PostgreSQL)У виробничому середовищі суворо заборонено використовувати обліковий запис postgres для підключення з Application Server. Створюється окремий користувач з обмеженими правами виключно на базу даних проєкту.SQL-- Підключення до консолі psql від імені адміністратора
CREATE DATABASE iot_production;
-- Створення користувача зі складним паролем (який буде прописаний у.env)
CREATE USER bot_user WITH ENCRYPTED PASSWORD 'StrongProductionPassword!2026';
-- Надання прав на базу даних
GRANT ALL PRIVILEGES ON DATABASE iot_production TO bot_user;
-- Позбавлення користувача можливості створювати інші бази даних чи ролі
ALTER USER bot_user NOCREATEDB NOCREATEROLE;
Після створення користувача необхідно переконатися, що у файлі конфігурації pg_hba.conf дозволено автентифікацію за паролем (scram-sha-256 або md5) для локальних з'єднань (127.0.0.1/32), і база даних не "слухає" зовнішні мережеві інтерфейси (listen_addresses = 'localhost').5. Конфігурація серверів: Nginx та WebhookTelegram Bot API вимагає, щоб вебхуки приймалися виключно по протоколу HTTPS. Nginx бере на себе відповідальність за криптографію, звільняючи від цієї задачі Python-додаток.Створіть конфігураційний файл /etc/nginx/sites-available/iot-bot:Nginx# Блок для автоматичного редиректу з HTTP на HTTPS
server {
    listen 80;
    server_name bot.yourdomain.com;
    return 301 https://$host$request_uri;
}

server {
    listen 443 ssl;
    server_name bot.yourdomain.com;

    # Шляхи до сертифікатів (генеруються автоматично через Certbot)
    ssl_certificate /etc/letsencrypt/live/bot.yourdomain.com/fullchain.pem;
    ssl_certificate_key /etc/letsencrypt/live/bot.yourdomain.com/privkey.pem;

    # Суворі налаштування шифрування (згідно з сучасними стандартами безпеки)
    ssl_protocols TLSv1.2 TLSv1.3;
    ssl_prefer_server_ciphers on;

    # Маршрутизація трафіку на локальний Application Server
    location /webhook {
        proxy_pass http://127.0.0.1:8080;
        
        # Передача правильних заголовків для визначення реальної IP-адреси клієнта (сервера Telegram)
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
    }
}
Активуйте конфігурацію та згенеруйте сертифікат:Bashsudo ln -s /etc/nginx/sites-available/iot-bot /etc/nginx/sites-enabled/
sudo certbot --nginx -d bot.yourdomain.com
sudo systemctl reload nginx
6. Розгортання коду та управління процесом (Systemd)Код проєкту клонується в оптимізовану директорію, наприклад /opt/temp-n-hum-monitoring. Запуск програми від імені користувача root (суперкористувача) категорично заборонений з міркувань безпеки. Створюється спеціальний непривілейований системний користувач iot_app.Процес повинен працювати як демон, автоматично перезапускатися у випадку збоїв та обмежуватися у споживанні ресурсів (захист від потенційних витоків пам'яті — memory leaks). Для цього створюється Unit-файл Systemd /etc/systemd/system/iot-bot.service:Ini, TOML[Unit]
Description=IoT Microclimate Telegram Bot Daemon
# Сервіс запуститься лише після завантаження мережі та бази даних
After=network.target postgresql.service


# Запуск від імені непривілейованого користувача
User=iot_app
Group=iot_app
WorkingDirectory=/opt/temp-n-hum-monitoring

# Підвантаження виробничої конфігурації
EnvironmentFile=/opt/temp-n-hum-monitoring/.env

# Команда запуску з використанням інтерпретатора з віртуального середовища
ExecStart=/opt/temp-n-hum-monitoring/venv/bin/python main.py

# Прагматичні налаштування відмовостійкості:
# Завжди перезапускати процес у разі його аварійного завершення
Restart=always
# Затримка перед перезапуском, щоб уникнути циклічного падіння (Crash Loop)
RestartSec=5
# Жорстке обмеження використання оперативної пам'яті (щоб захистити СУБД)
MemoryLimit=400M

[Install]
WantedBy=multi-user.target
Активація та запуск служби:Bashsudo systemctl daemon-reload
sudo systemctl enable iot-bot
sudo systemctl start iot-bot
7. Перевірка працездатності (Smoke Testing)Після розгортання DevOps-інженер зобов'язаний виконати перевірку працездатності (Smoke test) для підтвердження того, що система готова приймати трафік.Перевірка статусу демона: Виконайте sudo systemctl status iot-bot. Статус має бути active (running). Якщо процес перебуває у стані activating або failed, сталася конфігураційна помилка.Аналіз логів: Перегляньте останні записи: sudo journalctl -u iot-bot -f -n 50. У логах має відображатися успішне підключення до PostgreSQL та запуск Webhook-сервера. Будь-які повідомлення типу Traceback або Connection refused свідчать про помилку.Мережева перевірка (Network Health): Відправте HTTP-запит до вашого домену: curl -I https://bot.yourdomain.com/webhook. Очікувана відповідь не повинна бути 502 Bad Gateway. Nginx повинен успішно проксіювати запит.Наскрізне тестування (End-to-End E2E): Згенеруйте тестовий пакет даних від вузла DHT11 (фізично або за допомогою скрипта-емулятора). Перевірте наявність запису в базі даних: SELECT * FROM measurements ORDER BY timestamp DESC LIMIT 1;. Увійдіть у Telegram і надішліть команду адміністратора; бот повинен відповісти з коректними даними.