@echo off
setlocal
cd /d "%~dp0"
where flutter >nul 2>nul
if errorlevel 1 (
  echo Flutter SDK was not found. Install Flutter and Android Studio, then add flutter to PATH.
  pause
  exit /b 1
)
if not exist android (
  echo Creating Android platform files...
  flutter create --platforms=android --org com.almaalla .
  if errorlevel 1 goto failed
)
flutter pub get
if errorlevel 1 goto failed
flutter build apk --release
if errorlevel 1 goto failed
echo.
echo APK created at: build\app\outputs\flutter-apk\app-release.apk
pause
exit /b 0
:failed
echo Build failed. Read the error above and resolve the listed Android/Flutter setup issue.
pause
exit /b 1
