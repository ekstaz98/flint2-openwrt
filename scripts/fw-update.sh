#!/bin/sh
# ============================================================
# fw-update.sh — проверка и скачивание обновления прошивки OpenWrt
#               и совместимых пакетов AmneziaWG (Flint 2 / GL-MT6000)
# v1.0, 20.12.2026. Каноническое место: /root/scripts/fw-update.sh
#
# Что делает:
#   - определяет текущую версию OpenWrt, целевую платформу и профиль (из board_name);
#   - проверяет последнюю стабильную версию на downloads.openwrt.org;
#   - при доступном обновлении проверяет, выпущен ли AmneziaWG под НОВЫЙ релиз:
#     kmod собирается под конкретное ядро — с несовпадающим ABI модуль не заведётся,
#     и туннель после прошивки останется без VPN;
#   - скачивает в /tmp: прошивку + официальные sha256sums (сверка SHA-256) и,
#     если AmneziaWG совместим, 4 APK из релиза GitHub;
#   - ПРОШИВКУ НЕ ВЫПОЛНЯЕТ: запуск sysupgrade — вручную пользователем
#     (sysupgrade -k /tmp/<файл>.bin либо LuCI → System → Backup/Flash Firmware,
#     галка Keep settings and configuration). Только sysupgrade.bin, не factory.bin.
#
# Запуск:
#   sh fw-update.sh              — full: проверка, затем скачивание при готовности
#   sh fw-update.sh check        — только проверка, ничего не качает
#   sh fw-update.sh download     — скачивание (после прошедшей проверки)
#   sh fw-update.sh full --force — скачать прошивку даже если AmneziaWG под новый
#                                  релиз ещё не выпущен (туннель после обновления
#                                  работать НЕ будет, пока пакеты не появятся).
#
# Отладка/тесты (не нужны в обычной работе):
#   TEST_OPENWRT_RELEASE=25.12.5  — подменить текущую версию
#   TEST_RELEASES_HTML=<файл>     — использовать локальный индекс релизов вместо сети
#   TEST_AWG_LATEST_JSON=<файл>   — использовать локальный JSON релиза AWG вместо сети
#
# Требования: busybox ash; curl или wget; рабочий WAN (напрямую или через туннель).
# ============================================================

die() { echo "ОШИБКА: $*"; exit 1; }

# --- параметры запуска -------------------------------------------------
MODE="full"
FORCE=""
for a in "$@"; do
  case "$a" in
    check)    MODE="check" ;;
    download) MODE="download" ;;
    full)     MODE="full" ;;
    --force)  FORCE="1" ;;
    *) die "неизвестный аргумент: $a (см. заголовок скрипта)" ;;
  esac
done

URL_REL="https://downloads.openwrt.org/releases"
URL_AWG="https://api.github.com/repos/Slava-Shchipunov/awg-openwrt/releases/latest"
DL="/tmp"
AWG_PKGS="kmod-amneziawg amneziawg-tools luci-proto-amneziawg luci-i18n-amneziawg-ru"

fetch() { # $1 URL, $2 файл
  if command -v curl >/dev/null 2>&1; then
    curl -fsSL -o "$2" "$1"
  else
    wget -q -O "$2" "$1"
  fi
}

ver_num() { # $1 версия X.Y.Z -> число для сравнения
  echo "$1" | awk -F. '{ printf "%d", ($1 * 1000000) + ($2 * 1000) + $3 }'
}

# --- текущая версия и профиль ------------------------------------------
TARGET_URL="mediatek/filogic"
TARGET_FILE="mediatek-filogic"
TARGET_AWG="mediatek_filogic"
ARCH="aarch64_cortex-a53"
PROFILE="glinet_gl-mt6000"

if [ -n "$TEST_OPENWRT_RELEASE" ]; then
  CUR="$TEST_OPENWRT_RELEASE"
else
  [ -r /etc/openwrt_release ] || die "нет /etc/openwrt_release — это OpenWrt?"
  . /etc/openwrt_release
  CUR="$DISTRIB_RELEASE"
  [ -n "$DISTRIB_TARGET" ] && TARGET_URL="$DISTRIB_TARGET" && { TARGET_FILE=$(echo "$DISTRIB_TARGET" | sed 's|/|-|'); TARGET_AWG=$(echo "$DISTRIB_TARGET" | sed 's|/|_|'); }
  [ -n "$DISTRIB_ARCH" ] && ARCH="$DISTRIB_ARCH"
fi
[ -r /tmp/sysinfo/board_name ] && PROFILE=$(sed 's/,/_/g' /tmp/sysinfo/board_name)

# --- последняя стабильная версия ----------------------------------------
RH="$DL/openwrt-releases.html"
if [ -n "$TEST_RELEASES_HTML" ]; then
  [ -r "$TEST_RELEASES_HTML" ] || die "не найден тестовый индекс: $TEST_RELEASES_HTML"
  RH="$TEST_RELEASES_HTML"
else
  fetch "$URL_REL/" "$RH" || die "не удалось получить список релизов OpenWrt (WAN? curl/wget?)"
fi

NEWLIST=$(grep -oE 'href="[0-9]+(\.[0-9]+)+/"' "$RH" | sed 's/.*"\(.*\)\/"/\1/' | grep -v -- '-rc' | sort -u)
[ -n "$NEWLIST" ] || die "не найдено ни одного релиза в индексе $URL_REL/"

BEST=""; BESTN=0
for v in $NEWLIST; do
  n=$(ver_num "$v")
  if [ "$n" -gt "$BESTN" ]; then BESTN="$n"; BEST="$v"; fi
done
[ -n "$BEST" ] || die "не удалось определить последнюю версию"

CURN=$(ver_num "$CUR")

echo "Текущая версия OpenWrt: $CUR ($TARGET_FILE, $ARCH, профиль $PROFILE)"
echo "Последний стабильный релиз: $BEST"
echo

if [ "$CURN" -ge "$BESTN" ]; then
  echo "Обновление прошивки не требуется — стоит последняя стабильная версия."
  echo
  echo "Установленные пакеты AmneziaWG:"
  apk list -I 2>/dev/null | grep -i amneziawg || echo "  (не найдены)"
  exit 0
fi

FW_NAME="openwrt-${BEST}-${TARGET_FILE}-${PROFILE}-squashfs-sysupgrade.bin"

# --- совместимость AmneziaWG ---------------------------------------------
echo "Проверка совместимости AmneziaWG с релизом $BEST ..."
AJ="$DL/awg-latest.json"
if [ -n "$TEST_AWG_LATEST_JSON" ]; then
  [ -r "$TEST_AWG_LATEST_JSON" ] || die "не найден тестовый JSON: $TEST_AWG_LATEST_JSON"
  AJ="$TEST_AWG_LATEST_JSON"
else
  fetch "$URL_AWG" "$AJ" || die "не удалось получить список релизов AmneziaWG (GitHub API)"
fi

AWG_TAG=$(sed -n 's/.*"tag_name": *"\([^"]*\)".*/\1/p' "$AJ" | head -n1)
[ -n "$AWG_TAG" ] || die "не удалось определить последний релиз AmneziaWG"

URLS=$(grep -oE '"browser_download_url": *"[^"]+"' "$AJ" | sed 's/.*: *"//; s/"$//')

AWG_OK=1
MISSING=""
for p in $AWG_PKGS; do
  echo "$URLS" | grep -q "${p}_v${BEST}_${ARCH}_${TARGET_AWG}.apk" || { AWG_OK=0; MISSING="$MISSING $p"; }
done

if [ "$AWG_OK" = "1" ]; then
  echo "  OK: пакет AmneziaWG v${BEST} выпущен (последний релиз AWG: $AWG_TAG)."
else
  echo "  НЕТ совместимых пакетов AmneziaWG под релиз $BEST"
  echo "  (последний релиз AWG: $AWG_TAG; отсутствуют:$MISSING)"
  echo "  После прошивки на $BEST туннель НЕ поднимется, пока пакеты не выйдут."
  if [ -z "$FORCE" ]; then
    echo
    echo "Скачивание прошивки отменено. Проверьте позже: sh /root/scripts/fw-update.sh"
    echo "(если очень нужно — sh /root/scripts/fw-update.sh full --force)"
    exit 2
  fi
  echo "  --force: скачиваю прошивку по вашему указанию."
fi

if [ "$MODE" = "check" ]; then
  echo
  echo "Режим check: скачивание не выполнялось."
  exit 0
fi

# --- скачивание прошивки и сверка SHA-256 --------------------------------
echo
echo "Скачивание прошивки: $FW_NAME"
fetch "$URL_REL/$BEST/targets/$TARGET_URL/sha256sums" "$DL/openwrt-sha256sums" \
  || die "не удалось скачать sha256sums"
fetch "$URL_REL/$BEST/targets/$TARGET_URL/$FW_NAME" "$DL/$FW_NAME" \
  || die "не удалось скачать прошивку"

WANT=$(grep "  ${FW_NAME}\$" "$DL/openwrt-sha256sums" | awk '{print $1}')
[ -n "$WANT" ] || die "имя $FW_NAME не найдено в официальных sha256sums"
GOT=$(sha256sum "$DL/$FW_NAME" | awk '{print $1}')
[ "$GOT" = "$WANT" ] || die "SHA-256 прошивки не совпал с официальным! ($GOT vs $WANT) — удалите файл и повторите"
echo "  SHA-256 совпадает с официальным: $GOT"

# --- скачивание APK AmneziaWG --------------------------------------------
if [ "$AWG_OK" = "1" ]; then
  echo
  echo "Скачивание пакетов AmneziaWG ($AWG_TAG):"
  for p in $AWG_PKGS; do
    U=$(echo "$URLS" | grep "${p}_v${BEST}_${ARCH}_${TARGET_AWG}.apk" | head -n1)
    [ -n "$U" ] || die "не найден URL для $p"
    fetch "$U" "$DL/${p}_v${BEST}_${ARCH}_${TARGET_AWG}.apk" \
      && echo "  скачан: ${p}_v${BEST}_${ARCH}_${TARGET_AWG}.apk ($(wc -c < "$DL/${p}_v${BEST}_${ARCH}_${TARGET_AWG}.apk") Б)" \
      || die "не удалось скачать $p"
  done
fi

echo
echo "=== Готово к прошивке ==="
echo "1) (рекомендуется) sh /etc/backup.sh — свежий бэкап конфига на USB"
echo "2) Прошивка с сохранением настроек:"
echo "   sysupgrade -k $DL/$FW_NAME"
echo "   или LuCI → System → Backup/Flash Firmware → галка Keep settings"
echo "3) После перезагрузки: установите пакеты AWG и нужные наборы (sh /root/scripts/install.sh),"
echo "   затем sh /root/scripts/status.sh — сводная проверка."
[ "$AWG_OK" = "0" ] && echo "ВНИМАНИЕ: пакеты AmneziaWG под $BEST НЕ скачаны (не выпущены) — туннель после прошивки не поднимется."
exit 0
