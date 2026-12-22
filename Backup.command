#!/bin/bash
set -eu
cd "$(dirname "$0")"
echo "Резервная копия GL-MT6000 по SSH. Сверьте ключ устройства при первом подключении. Пароль вводите только в Terminal."
./flintctl backup
echo "Проверенный архив сохранён по указанному выше пути. Не отправляйте его в Git."
open "$HOME/Library/Application Support/Flint2"
