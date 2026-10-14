#!/usr/bin/env bash
# Builds the website (build/web) on a host without Flutter, such as Cloudflare
# Pages: fetches Flutter, then builds with the settings in the host's
# environment variables (config/dev.json stays on your computer). The Firebase
# keys stay out on purpose: push notifications are for the phones.
# Extra arguments go to `flutter build web`.
set -euo pipefail

: "${SUPABASE_URL:?Add SUPABASE_URL to the hosting environment variables}"
: "${SUPABASE_ANON_KEY:?Add SUPABASE_ANON_KEY to the hosting environment variables}"

FLUTTER_VERSION=3.38.5
if ! command -v flutter >/dev/null; then
  sdk="$HOME/flutter-$FLUTTER_VERSION"
  [ -x "$sdk/bin/flutter" ] ||
    git clone --quiet --depth 1 --branch "$FLUTTER_VERSION" https://github.com/flutter/flutter.git "$sdk"
  export PATH="$sdk/bin:$PATH"
fi

flutter build web --release \
  --dart-define=SUPABASE_URL="$SUPABASE_URL" \
  --dart-define=SUPABASE_ANON_KEY="$SUPABASE_ANON_KEY" \
  --dart-define=GOOGLE_WEB_CLIENT_ID="${GOOGLE_WEB_CLIENT_ID:-}" \
  --dart-define=APPLE_ON_WEB="${APPLE_ON_WEB:-false}" \
  "$@"
