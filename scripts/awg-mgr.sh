#!/bin/sh
# ============================================================
# awg-mgr.sh — управление туннелем AmneziaWG (Flint 2, OpenWrt 25.12.6)
# v1.0, 16.12.2026. Каноническое место: /root/scripts/awg-mgr.sh
#
# Команды:
#   check              — состояние туннеля: хендшейк, маршруты, ip rule, DNS
#   single             — привести пиров к РОВНО ОДНОМУ, восстановить
#                        AllowedIPs=0.0.0.0/0 и Route Allowed IPs, поднять ifup
#   apply-conf FILE    — применить конфиг .conf через SSH (замена импорта LuCI)
#   on | off | restart — управление туннелем (ifup/ifdown + проверка)
#   fail-open          — резервная метрика 10 для WAN: интернет остаётся при
#                        падении туннеля (шаг 6 инструкции)
#
# Главный урок 16.12: у пира должен быть РОВНО ОДИН пир (дубликаты LuCI добавляет
# при повторном импорте — тогда AllowedIPs снимаются в рантайме и маршруты теряются)
# и route_allowed_ips='1' (без галочки маршруты в туннель не появляются).
# Рецепт при деградации туннеля: первым делом `awg-mgr.sh single`, потом `check`.
# ============================================================

PT_DEFAULT="amneziawg_awg"

die() { echo "ОШИБКА: $*"; exit 1; }

# тип секции пира (определяем динамически, на случай смены протокола плагином)
peer_type() {
    local t
    t=$(uci -q show network 2>/dev/null | grep -E '^network\.[^=]+=amneziawg_[a-z0-9_]+$' | head -n1 | sed -n 's/^network\.[^=]*=//p')
    echo "${t:-$PT_DEFAULT}"
}

peer_count() {
    local PT; PT=$(peer_type)
    uci -q show network 2>/dev/null | grep -cE "^network\.[^=]+=$PT\$"
}

# --- single: ровно один пир + route_allowed_ips + allowed_ips 0.0.0.0/0 ------
cleanup_peers() {
    local PT n i cur
    PT=$(peer_type)
    n=$(peer_count)
    if [ "$n" -gt 1 ]; then
        echo "== Найдено пиров: $n. Лишние удаляются (остаётся первый)."
        i=$((n-1))
        while [ "$i" -ge 1 ]; do
            uci delete "network.@$PT[$i]"
            i=$((i-1))
        done
        uci commit network
    elif [ "$n" -eq 0 ]; then
        die "секций пира нет — импортируйте конфиг в LuCI (шаг 5.2) или запустите: awg-mgr.sh apply-conf <файл>"
    fi
    uci set "network.@$PT[0].route_allowed_ips=1"
    # восстановить AllowedIPs=0.0.0.0/0, если список опустел
    cur=$(uci -q get "network.@$PT[0].allowed_ips" 2>/dev/null)
    case " $cur " in
        *" 0.0.0.0/0 "*) ;;
        *) uci add_list "network.@$PT[0].allowed_ips=0.0.0.0/0"
           echo "== AllowedIPs 0.0.0.0/0 восстановлен" ;;
    esac
}

cmd_single() {
    [ "$(uci -q get network.awg.proto)" = "amneziawg" ] || die "интерфейс awg не настроен (шаги 4–5 инструкции)"
    cleanup_peers
    uci commit network
    echo "== ifup awg..."
    ifdown awg; sleep 5; ifup awg
    sleep 15
    cmd_check
}

# --- парсер .conf: строки "I|ключ|значение" (Interface) и "P|ключ|значение" (Peer)
parse_conf() {
    awk '
        /^[ \t]*\[/{s=tolower($0); next}
        {
            line=$0; sub(/[ \t]*#.*$/, "", line)
            n=index(line,"="); if(n==0) next
            k=tolower(substr(line,1,n-1)); gsub(/[ \t]/,"",k)
            v=substr(line,n+1); gsub(/^[ \t]+/,"",v); gsub(/[ \t]+$/,"",v)
            if (s=="[interface]") printf "I|%s|%s\n", k, v
            else if (s=="[peer]")     printf "P|%s|%s\n", k, v
        }' "$1"
}

cmd_apply_conf() {
    local f="$1"
    [ -n "$f" ] || die "укажите файл: awg-mgr.sh apply-conf /tmp/awg-client.conf"
    [ -f "$f" ] || die "файл не найден: $f (с ПК: scp -O awg-client.conf root@192.168.0.1:/tmp/)"
    [ "$(uci -q get network.awg.proto)" = "amneziawg" ] || die "интерфейс awg не настроен (шаги 4–5 инструкции)"

    local PT PK ADDR EP PUB PSK KEEP ALLOWED=""
    local JC JMIN JMAX S1 S2 H1 H2 H3 H4
    local tmp; tmp=$(mktemp /tmp/awgmgr.XXXXXX)
    parse_conf "$f" > "$tmp"

    while IFS='|' read -r sec k v; do
        case "$sec $k" in
            "I privatekey") PK="$v" ;;
            "I address")    ADDR="$v" ;;
            "I jc")   JC="$v" ;;
            "I jmin") JMIN="$v" ;;
            "I jmax") JMAX="$v" ;;
            "I s1")   S1="$v" ;;
            "I s2")   S2="$v" ;;
            "I h1")   H1="$v" ;;
            "I h2")   H2="$v" ;;
            "I h3")   H3="$v" ;;
            "I h4")   H4="$v" ;;
            "I dns")  : ;;  # DNS из конфига игнорируем — на шлюзе решает dnsmasq/AdGuard
            "P publickey")          PUB="$v" ;;
            "P presharedkey")       PSK="$v" ;;
            "P endpoint")           EP="$v" ;;
            "P persistentkeepalive") KEEP="$v" ;;
            "P allowedips")
                local oldIFS="$IFS"; IFS=','
                for a in $v; do
                    a=$(echo "$a" | sed 's/^[ \t]*//;s/[ \t]*$//')
                    [ -n "$a" ] && ALLOWED="$ALLOWED $a"
                done
                IFS="$oldIFS" ;;
        esac
    done < "$tmp"
    rm -f "$tmp"

    [ -n "$PK" ]  || die "в конфиге нет PrivateKey"
    [ -n "$PUB" ] || die "в конфиге нет PublicKey пира"
    [ -n "$EP" ]  || die "в конфиге нет Endpoint"
    [ -n "$ADDR" ] || die "в конфиге нет Address"

    echo "== Конфиг распознан: endpoint $EP, AllowedIPs:$ALLOWED"
    echo "   (строка DNS проигнорирована — на шлюзе DNS решает dnsmasq/AdGuard)"

    cleanup_peers
    local P="network.@$(peer_type)[0]"

    uci set network.awg.private_key="$PK"
    uci set network.awg.addresses="$ADDR"
    if [ -n "$JC" ]; then
        uci set network.awg.jc="$JC";  uci set network.awg.jmin="$JMIN"
        uci set network.awg.jmax="$JMAX"; uci set network.awg.s1="$S1"
        uci set network.awg.s2="$S2";  uci set network.awg.h1="$H1"
        uci set network.awg.h2="$H2";  uci set network.awg.h3="$H3"
        uci set network.awg.h4="$H4"
    else
        # конфиг без обфускации: старые параметры удалить, иначе нулевой RX
        for o in jc jmin jmax s1 s2 h1 h2 h3 h4; do uci -q delete "network.awg.$o"; done
        echo "   Обфускации в конфиге нет — прежние параметры Jc/S/H удалены"
    fi

    uci set "$P.public_key=$PUB"
    if [ -n "$PSK" ]; then uci set "$P.preshared_key=$PSK"
    else uci -q delete "$P.preshared_key"; echo "   PresharedKey в конфиге нет — старый удалён"; fi

    local eip="${EP%:*}" eport="${EP##*:}"
    eip="${eip#[}"; eip="${eip%]}"
    uci set "$P.endpoint_host=$eip"
    uci set "$P.endpoint_port=$eport"

    local cur_ips; cur_ips=$(uci -q get "$P.allowed_ips" 2>/dev/null)
    for a in $cur_ips; do uci del_list "$P.allowed_ips=$a"; done
    for a in $ALLOWED; do uci add_list "$P.allowed_ips=$a"; done
    uci set "$P.persistent_keepalive=${KEEP:-25}"
    uci set "$P.route_allowed_ips=1"
    uci set network.awg.auto=1
    uci commit network

    echo "== ifup awg..."
    ifdown awg; sleep 5; ifup awg
    sleep 15

    # если сервер не раздаёт IPv6 — убрать ::/0, иначе v6-клиенты уйдут в мёртвый туннель
    if echo "$ALLOWED" | grep -q '::/0'; then
        if ! ifstatus awg 2>/dev/null | grep -q '"ipv6-address"'; then
            uci del_list "$P.allowed_ips=::/0"
            uci commit network
            ifdown awg; sleep 5; ifup awg
            echo "   IPv6 от сервера нет — ::/0 удалён из AllowedIPs, туннель переподнят"
            sleep 10
        fi
    fi
    cmd_check
}

# --- управление ---------------------------------------------------------------
cmd_off() {
    ifdown awg
    sleep 5
    echo "== Туннель опущен. Маршрут сейчас:"
    ip route get 8.8.8.8 2>&1 | head -n1
    echo "   (должен быть via ... dev eth1 — fail-open, иначе трафик без интернета)"
    echo "   Вернуть: awg-mgr.sh on"
}

cmd_on() {
    ifup awg
    sleep 15
    cmd_check
}

cmd_restart() {
    ifdown awg; sleep 5; ifup awg
    sleep 15
    cmd_check
}

# --- fail-open: резервная метрика WAN -----------------------------------------
cmd_fail_open() {
    uci set network.wan.metric=10
    uci commit network
    ifdown wan; ifup wan
    echo "== WAN-маршрут получил метрику 10. Текущие default-маршруты:"
    ip route show default
    echo "   Ожидание: две строки — dev awg (туннель) и via ... dev eth1 metric 10 (резерв)."
}

# --- check ---------------------------------------------------------------------
cmd_check() {
    echo "=== awg show awg (хендшейк должен быть свежим, RX > 0) ==="
    awg show awg 2>/dev/null | tail -n 10 || echo "интерфейс awg не поднят"
    echo "=== ip route get 8.8.8.8 (ожидание: dev awg) ==="
    ip route get 8.8.8.8 2>&1 | head -n1
    echo "=== ip route get 77.88.8.8 mark 65536 (ожидание: via ... dev eth1, RU напрямую) ==="
    ip route get 77.88.8.8 mark 65536 2>&1 | head -n1
    echo "=== ip rule (fwmark 0x10000 -> table 100 prio 29999) ==="
    ip rule | grep fwmark || echo "   правил fwmark не найдено — RU-direct не применён?"
    echo "=== DNS роутера (nslookup через себя) ==="
    nslookup ya.ru 127.0.0.1 2>&1 | tail -n 4
    echo "=== Подсказки ==="
    echo "   ifdown/ifup асинхронны: проверка только после sleep 5 (off) / sleep 15 (on)."
    echo "   Хендшейка нет, RX ~ 0 — проверьте обфускацию и endpoint (apply-conf / перевыпуск в кабинете)."
}

case "$1" in
    check)      cmd_check ;;
    single)     cmd_single ;;
    apply-conf) shift; cmd_apply_conf "$1" ;;
    on)         cmd_on ;;
    off)        cmd_off ;;
    restart)    cmd_restart ;;
    fail-open)  cmd_fail_open ;;
    *) echo "Использование: $0 check | single | apply-conf FILE | on | off | restart | fail-open" ;;
esac
