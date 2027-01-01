@echo off
chcp 65001 >nul
cd /d "%~dp0"
set "PY=%LOCALAPPDATA%\Programs\Python\Python312\python.exe"
if not exist "%PY%" set "PY=python"
if not exist "output\fish_score" mkdir "output\fish_score"

echo ==== %date% %time% fish daily start ==== >> "output\fish_score\cron.log"
"%PY%" -u "tools\run_fish_daily.py" >> "output\fish_score\cron.log" 2>&1
set "RC=%ERRORLEVEL%"
echo ==== %date% %time% fish daily end (exit %RC%) ==== >> "output\fish_score\cron.log"
exit /b %RC%
