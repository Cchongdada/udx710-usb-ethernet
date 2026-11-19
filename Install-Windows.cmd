@echo off
setlocal
cd /d "%~dp0"
if not exist .venv\Scripts\python.exe (
 py -3 -m venv .venv
 if errorlevel 1 goto failed
)
.venv\Scripts\python.exe -m pip install -r requirements.txt
if errorlevel 1 goto failed
.venv\Scripts\python.exe install.py --install %*
if errorlevel 1 goto failed
echo Installation complete. Read README before reconnecting or rebooting.
pause
exit /b 0
:failed
echo Installation stopped. Do not force install on an unmatched device.
pause
exit /b 1
