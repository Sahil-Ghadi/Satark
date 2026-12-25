#!/usr/bin/env bash
set -euo pipefail

if ! command -v flutter >/dev/null 2>&1; then
  if [ ! -d "$HOME/flutter" ]; then
    git clone https://github.com/flutter/flutter.git --depth 1 -b stable "$HOME/flutter"
  fi
  export PATH="$HOME/flutter/bin:$PATH"
fi

flutter config --enable-web --no-analytics

cd app
flutter pub get
flutter build web --release --no-wasm-dry-run \
  --dart-define=SATARK_API_URL="${SATARK_API_URL:-https://satark-bharat.onrender.com}" \
  --dart-define=SATARK_SERVICE_KEY="${SATARK_SERVICE_KEY:-}"

