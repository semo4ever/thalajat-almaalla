#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
command -v flutter >/dev/null 2>&1 || {
  echo "Flutter SDK not found. Install Flutter and Android Studio, then add flutter to PATH." >&2
  exit 1
}
if [ ! -d android ]; then
  echo "Creating Android platform files..."
  flutter create --platforms=android --org com.almaalla .
fi
flutter pub get
flutter build apk --release
echo
echo "APK created at: build/app/outputs/flutter-apk/app-release.apk"
