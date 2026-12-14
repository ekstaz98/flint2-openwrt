@echo off
rem Router / network diagnostics for Flint 2 (OpenWrt) at 192.168.0.1
rem Saves report to Desktop and opens it in Notepad

set OUT=%USERPROFILE%\Desktop\router_diagnostics.txt

echo Network diagnostics started %date% %time% > "%OUT%"

echo. >> "%OUT%"
echo === IPCONFIG ALL === >> "%OUT%"
ipconfig /all >> "%OUT%" 2>&1

echo. >> "%OUT%"
echo === WLAN INTERFACE === >> "%OUT%"
netsh wlan show interfaces >> "%OUT%" 2>&1

echo. >> "%OUT%"
echo === PING ROUTER 192.168.0.1 === >> "%OUT%"
ping 192.168.0.1 -n 4 >> "%OUT%" 2>&1

echo. >> "%OUT%"
echo === PING 8.8.8.8 === >> "%OUT%"
ping 8.8.8.8 -n 4 >> "%OUT%" 2>&1

echo. >> "%OUT%"
echo === PING YA.RU === >> "%OUT%"
ping ya.ru -n 4 >> "%OUT%" 2>&1

echo. >> "%OUT%"
echo === NSLOOKUP YA.RU === >> "%OUT%"
nslookup ya.ru >> "%OUT%" 2>&1

echo. >> "%OUT%"
echo === TRACERT TO 8.8.8.8 === >> "%OUT%"
tracert -d -h 10 8.8.8.8 >> "%OUT%" 2>&1

echo. >> "%OUT%"
echo === DIAGNOSTICS COMPLETE === >> "%OUT%"
notepad "%OUT%"
