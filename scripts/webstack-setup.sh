#!/bin/sh
# ============================================================
# webstack-setup.sh — шаг 15 инструкции: nginx + PHP-FPM + MariaDB
# v1.0, 16.12.2026. Каноническое место: /root/scripts/webstack-setup.sh
#
# all    — конфиги и старт всех трёх (после sh install.sh web)
# secure — «безопасная установка» MariaDB: эквивалент ответов
#          mysql_secure_installation из инструкции (root ходит через unix-сокет)
# db     — база web + пользователь web + dbtest.php (интерактивно, шаг 15.5)
#
# Проверено на живом роутере 14.12: nginx-full 1.30.7, PHP 8.4 через php8-fpm,
# MariaDB 11.8 (init-скрипт /etc/init.d/mysqld, каталог данных на USB).
# 80/443 заняты uhttpd (LuCI) — nginx живёт на 8080; 8080 и 3306 наружу не пробрасывать.
# ============================================================

die() { echo "ОШИБКА: $*"; exit 1; }

cmd_all() {
    # ---------- PHP-FPM ----------
    WCONF=$(find /etc -name "www.conf" 2>/dev/null | head -n1)
    [ -n "$WCONF" ] || die "не найден www.conf — установите набор: sh install.sh web"
    PINI=$(find /etc -name "php.ini" 2>/dev/null | head -n1)
    [ -n "$PINI" ] || die "не найден php.ini"
    echo "== php-fpm pool: $WCONF"
    echo "== php.ini:      $PINI"

    # слушаем unix-сокет; владелец сокета — nobody:nogroup (иначе nginx получит 502)
    sed -i 's|^listen = .*|listen = /run/php8-fpm.sock|' "$WCONF"
    grep -q '^listen.owner' "$WCONF" || printf 'listen.owner = nobody\nlisten.group = nogroup\n' >> "$WCONF"
    # пользователя nginx в OpenWrt нет — встроенный nobody (группа nogroup)
    sed -i -e 's|^;user = .*|user = nobody|'   -e 's|^user = .*|user = nobody|' \
           -e 's|^;group = .*|group = nogroup|' -e 's|^group = .*|group = nogroup|' "$WCONF"

    # php.ini: doc_root ЗАКОММЕНТИРОВАТЬ (иначе FPM отвечает «No input file specified.»),
    # часовой пояс, лимиты загрузок
    sed -i 's|^doc_root|;doc_root|' "$PINI"
    grep -q '^date.timezone' "$PINI" || echo 'date.timezone = "Europe/Moscow"' >> "$PINI"
    sed -i 's|^upload_max_filesize = .*|upload_max_filesize = 512M|' "$PINI"
    sed -i 's|^post_max_size = .*|post_max_size = 512M|' "$PINI"

    # opcache выключить: на этой ARM-сборке он роняет воркеры FPM сигфолтом
    # (в CLI тот же PHP работает — падает только FPM)
    [ -f /etc/php8/20_opcache.ini ] && sed -i 's|^zend_extension|;zend_extension|' /etc/php8/20_opcache.ini

    /etc/init.d/php8-fpm enable
    /etc/init.d/php8-fpm restart
    echo "-- сокет FPM (ожидание: владелец nobody:nogroup):"
    ls -l /run/php8-fpm.sock 2>/dev/null || echo "  сокет не создан — logread | grep php"
    echo "  если nogroup отсутствует («cannot get gid for group nogroup») — замените строку на listen.mode = 0666"

    # ---------- nginx ----------
    uci set nginx.global.uci_enable=false
    uci commit nginx
    mkdir -p /var/log/nginx /mnt/sda1/www
    if [ ! -f /etc/nginx/fastcgi_params ]; then
        cat > /etc/nginx/fastcgi_params <<'FPEOF'
fastcgi_param  QUERY_STRING       $query_string;
fastcgi_param  REQUEST_METHOD     $request_method;
fastcgi_param  CONTENT_TYPE       $content_type;
fastcgi_param  CONTENT_LENGTH     $content_length;
fastcgi_param  HTTPS              off;
fastcgi_param  REDIRECT_STATUS    200;
FPEOF
        echo "fastcgi_params создан (в сборке его не было)"
    fi
    cat > /etc/nginx/nginx.conf <<'EOF'
user nobody nogroup;
worker_processes 2;
error_log /var/log/nginx/error.log warn;
events {
  worker_connections 256;
}
http {
  include /etc/nginx/mime.types;
  default_type application/octet-stream;
  sendfile on;
  keepalive_timeout 65;
  access_log /var/log/nginx/access.log;
  client_max_body_size 512m;
  server {
    listen 8080;
    server_name _;
    root /mnt/sda1/www;
    index index.php index.html;
    location / {
      try_files $uri $uri/ /index.php?$query_string;
    }
    location ~ \.php$ {
      include fastcgi_params;
      fastcgi_param SCRIPT_FILENAME $document_root$fastcgi_script_name;
      fastcgi_pass unix:/run/php8-fpm.sock;
    }
  }
}
EOF
    nginx -t || die "nginx.conf не прошёл проверку"
    /etc/init.d/nginx enable
    /etc/init.d/nginx restart
    netstat -tlnp 2>/dev/null | grep 8080 || echo "8080 не слушается (ошибка рестарта у procd бывает ложной — проверьте: ps | grep nginx)"
    echo "  «bind() to 0.0.0.0:80 failed» — uci_enable должен быть false и в конфиге не должно быть listen 80."

    # ---------- MariaDB ----------
    mkdir -p /mnt/sda1/mariadb
    chown -R mariadb:mariadb /mnt/sda1/mariadb
    sed -i 's|^# datadir.*|datadir               = /mnt/sda1/mariadb|' /etc/mysql/conf.d/50-server.cnf
    grep -n datadir /etc/mysql/conf.d/50-server.cnf
    uci set mysqld.general.enabled=1
    uci commit mysqld
    /etc/init.d/mysqld enable
    /etc/init.d/mysqld start
    echo "-- первый старт занимает 10–30 с (инициализация системных таблиц)..."
    sleep 20
    if netstat -tln 2>/dev/null | grep -q 3306; then
        echo "-- MariaDB слушает 127.0.0.1:3306 — ок"
    else
        echo "-- 3306 не слушается: инициализирую базу вручную (шаг 15.4)..."
        mariadb-install-db --user=mariadb --datadir=/mnt/sda1/mariadb && /etc/init.d/mysqld restart
        netstat -tln 2>/dev/null | grep 3306 || die "MariaDB не поднялась — logread | grep -iE 'mysqld|maria'"
    fi
    echo
    echo "== Стек поднят. Если база под сайтом ещё не нужна — дальше не обязательно:"
    echo "   sh $0 secure   (безопасная установка MariaDB)"
    echo "   sh $0 db       (база web + пользователь web + проверка связки)"
    echo "   Проверка phpinfo уже доступна: echo '<?php phpinfo(); ?>' > /mnt/sda1/www/index.php"
}

cmd_secure() {
    echo "== Эквивалент mysql_secure_installation с ответами из инструкции:"
    mysql -u root <<'EOF'
DELETE FROM mysql.user WHERE User='';
DELETE FROM mysql.user WHERE User='root' AND Host NOT IN ('localhost','127.0.0.1','::1');
DROP DATABASE IF EXISTS test;
DELETE FROM mysql.db WHERE Db LIKE 'test%';
FLUSH PRIVILEGES;
EOF
    echo "== Готово: анонимы удалены, root только локально, test-база удалена."
    echo "   Root ходит через unix-сокет без пароля (только с самого роутера)."
}

cmd_db() {
    [ -d /mnt/sda1/www ] || die "/mnt/sda1/www нет — сначала: sh $0 all"
    printf "Пароль пользователя web: "; read PW1
    printf "Ещё раз: "; read PW2
    [ -n "$PW1" ] || die "пустой пароль"
    [ "$PW1" = "$PW2" ] || die "пароли не совпали"

    mysql -u root <<EOF
CREATE DATABASE IF NOT EXISTS web CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
CREATE USER IF NOT EXISTS 'web'@'localhost' IDENTIFIED BY '$PW1';
ALTER USER 'web'@'localhost' IDENTIFIED BY '$PW1';
GRANT ALL PRIVILEGES ON web.* TO 'web'@'localhost';
FLUSH PRIVILEGES;
EOF
    # dbtest.php: пользователь web имеет права только на свою базу — чужие скрипты получат «Access denied»
    cat > /mnt/sda1/www/dbtest.php <<EOF
<?php
\$c = @new mysqli("127.0.0.1", "web", "$PW1", "web");
if (\$c->connect_error) { die("FAIL: " . \$c->connect_error); }
echo "mysqli OK: " . \$c->server_info;
\$c->close();
EOF
    echo "== База web и пользователь web созданы (пароль обновлён, если повторный запуск)."
    echo "   Проверка связки: http://192.168.0.1:8080/dbtest.php — ожидание «mysqli OK: ...»."
    echo "   Если FAIL: No such file or directory — MariaDB слушает только unix-сокет:"
    echo "   путь возьмите из grep -n socket /etc/mysql/conf.d/*.cnf и передайте 6-м аргументом mysqli."
    echo "   ПОСЛЕ проверки удалите dbtest.php (в нём пароль): rm /mnt/sda1/www/dbtest.php"
}

case "$1" in
    all)    cmd_all ;;
    secure) cmd_secure ;;
    db)     cmd_db ;;
    *) echo "Использование: $0 all | secure | db" ;;
esac
