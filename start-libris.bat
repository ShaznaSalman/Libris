@echo off
rem Starts Libris and opens it in the browser. Close this window to stop it.
cd /d "%~dp0server"
set PORT=8091
set ADMIN_PASSWORD=
set /p ADMIN_PASSWORD=Librarian password (or just press Enter to start without the librarian portal): 
start "" /b cmd /c "ping -n 6 127.0.0.1 >nul & start http://localhost:8091"
dart run bin/server.dart
pause
