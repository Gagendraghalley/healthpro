#!/usr/bin/env bash
# Runs the Health Pro website locally on http://localhost:3000, like a React
# dev server. Run from the sporthubs folder:
#
#   ./scripts/run_web.sh            # port 3000, or 3001 when 3000 is taken
#   ./scripts/run_web.sh 3001       # that port, exactly
#   SERVE_ONLY=1 ./scripts/run_web.sh
#                                   # serve without opening a browser; open
#                                   # the address in any browser yourself
#   FLUTTER_CHROME=1 ./scripts/run_web.sh
#                                   # Flutter's own Chrome window (debugger),
#                                   # where on a Mac location never works
#
# It opens the site in your own Chrome, not Flutter's window: on a Mac a
# browser started from the terminal asks for location as the terminal (VS
# Code), which isn't allowed it, so "Use my location" always failed there.
#
# In the terminal: r hot-reloads, R restarts, q quits.
set -euo pipefail

in_use() { lsof -nP -iTCP:"$1" -sTCP:LISTEN >/dev/null 2>&1; }

if [ $# -ge 1 ]; then
  PORT="$1"
  if in_use "$PORT"; then
    echo "Port $PORT is already in use. Stop what's on it, or pick another port." >&2
    exit 1
  fi
else
  PORT=3000
  if in_use 3000; then
    if in_use 3001; then
      echo "Ports 3000 and 3001 are both in use. Pass another: ./scripts/run_web.sh 3002" >&2
      exit 1
    fi
    echo "Port 3000 is in use; using 3001."
    PORT=3001
  fi
fi

cd "$(dirname "$0")/../apps/health_pro_app"
if [ ! -f env.json ]; then
  echo "apps/health_pro_app/env.json is missing: copy env.example.json to env.json and fill it in (see README)." >&2
  exit 1
fi

URL="http://localhost:$PORT"
DEVICE=web-server
if [ "${FLUTTER_CHROME:-0}" = 1 ]; then
  DEVICE=chrome
elif [ "${SERVE_ONLY:-0}" != 1 ] && command -v open >/dev/null; then
  # Once the site is served, open it in your own browser (Chrome if there).
  (
    for _ in $(seq 1 600); do
      if in_use "$PORT"; then
        open -a 'Google Chrome' "$URL" 2>/dev/null || open "$URL"
        exit 0
      fi
      sleep 1
    done
  ) &
fi

echo "Health Pro: $URL"
exec flutter run -d "$DEVICE" --web-hostname localhost --web-port "$PORT" --dart-define-from-file=env.json
