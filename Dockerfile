# The website on Railway: builds the Flutter web app, then serves it with Caddy.
# Railway hands the service's variables to the build as the ARGs below
# (config/dev.json stays on your computer). The Firebase keys stay out on
# purpose: push notifications are for the phones.

FROM ghcr.io/cirruslabs/flutter:3.38.5 AS build
WORKDIR /app
COPY pubspec.yaml pubspec.lock ./
RUN flutter pub get
COPY . .
ARG SUPABASE_URL
ARG SUPABASE_ANON_KEY
ARG GOOGLE_WEB_CLIENT_ID=""
ARG APPLE_ON_WEB=false
RUN flutter build web --release \
      --dart-define=SUPABASE_URL="$SUPABASE_URL" \
      --dart-define=SUPABASE_ANON_KEY="$SUPABASE_ANON_KEY" \
      --dart-define=GOOGLE_WEB_CLIENT_ID="$GOOGLE_WEB_CLIENT_ID" \
      --dart-define=APPLE_ON_WEB="$APPLE_ON_WEB"

FROM caddy:2.10-alpine
COPY Caddyfile /etc/caddy/Caddyfile
COPY --from=build /app/build/web /srv
