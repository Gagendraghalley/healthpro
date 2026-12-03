# Deployment Guidelines

## Overview
Health Pro deploys to three targets:
1. **Supabase** (Database, Auth, Storage, Edge Functions) - `scripts/deploy_supabase.sh`
2. **Cloudflare Pages** (Web) - `scripts/deploy_web.sh` or auto on push to main
3. **Mobile App Stores** (Android/iOS) - Manual Flutter builds

## Supabase Deployment

### Prerequisites
- Supabase project created
- `SUPABASE_ACCESS_TOKEN` (Personal Access Token)
- `SUPABASE_DB_PASSWORD` (Database password)
- Optional: `SUPABASE_PROJECT_REF` and `SUPABASE_DB_URL` for different project

### Required Secrets (Set Once)
```bash
# Core (required for production)
SMTP_HOST=smtp.gmail.com SMTP_USER=you@gmail.com SMTP_PASS=your-app-password \
SMTP_FROM='Health Pro <you@gmail.com>' SITE_URL=https://myhealthpro.pages.dev

# Google OAuth (when enabling)
GOOGLE_CLIENT_ID=....apps.googleusercontent.com GOOGLE_CLIENT_SECRET=GOCSPX-...

# Push Notifications (when enabling)
VAPID_PUBLIC_KEY=... VAPID_PRIVATE_KEY=... \
FCM_SERVICE_ACCOUNT_FILE=~/keys/health-pro-firebase.json

# Ask AI (when enabling)
CLOUDFLARE_ACCOUNT_ID=... CLOUDFLARE_AI_TOKEN=...

# Supplier API keys (when adding real supplier)
supabase secrets set SUPPLIER_MY_SUPPLIER_TOKEN=...
```

### Deploy Command
```bash
# Standard deploy (from repo root)
SUPABASE_ACCESS_TOKEN=sbp_... SUPABASE_DB_PASSWORD=... \
scripts/deploy_supabase.sh

# With Google OAuth
GOOGLE_CLIENT_ID=... GOOGLE_CLIENT_SECRET=... \
SUPABASE_ACCESS_TOKEN=sbp_... SUPABASE_DB_PASSWORD=... \
scripts/deploy_supabase.sh

# With Push Notifications
VAPID_PUBLIC_KEY=... VAPID_PRIVATE_KEY=... \
FCM_SERVICE_ACCOUNT_FILE=~/keys/health-pro-firebase.json \
SUPABASE_ACCESS_TOKEN=sbp_... SUPABASE_DB_PASSWORD=... \
scripts/deploy_supabase.sh

# With Ask AI
CLOUDFLARE_ACCOUNT_ID=... CLOUDFLARE_AI_TOKEN=... \
SUPABASE_ACCESS_TOKEN=sbp_... SUPABASE_DB_PASSWORD=... \
scripts/deploy_supabase.sh

# All together
VAPID_PUBLIC_KEY=... VAPID_PRIVATE_KEY=... \
FCM_SERVICE_ACCOUNT_FILE=~/keys/health-pro-firebase.json \
CLOUDFLARE_ACCOUNT_ID=... CLOUDFLARE_AI_TOKEN=... \
GOOGLE_CLIENT_ID=... GOOGLE_CLIENT_SECRET=... \
SMTP_HOST=... SMTP_USER=... SMTP_PASS=... SMTP_FROM=... SITE_URL=... \
SUPABASE_ACCESS_TOKEN=sbp_... SUPABASE_DB_PASSWORD=... \
scripts/deploy_supabase.sh
```

### What Deploy Script Does
1. **Applies migrations**: Only those not yet applied (tracks in `supabase_migrations` table)
2. **Deploys Edge Functions**: All functions in `supabase/functions/`
3. **Pushes auth config**: `supabase/config.toml` + email template
4. **Writes `env.json`**: Supabase URL + anon key to `apps/health_pro_app/env.json`
5. **Sets secrets**: All provided env vars stored as function secrets

### Re-running Deploy
- Safe to run multiple times
- Only applies new migrations
- Re-deploys functions (idempotent)
- Updates auth config
- Regenerates `env.json`

### Deploy to Different Project
```bash
SUPABASE_PROJECT_REF=new-ref \
SUPABASE_DB_URL=postgresql://postgres:password@host:port/postgres \
SUPABASE_ACCESS_TOKEN=sbp_... SUPABASE_DB_PASSWORD=... \
scripts/deploy_supabase.sh
```
- `SUPABASE_DB_URL`: Session pooler string from dashboard Connect button
- Password included in URL or set via `SUPABASE_DB_PASSWORD`

### Auth Config Note
- Free tier: "Email template modification not available" error
- Migrations and functions deploy BEFORE auth step fails
- SMTP required for auth template to work

## Database Management

### Migrations
```bash
# Create new migration (never edit applied ones)
# File: supabase/migrations/YYYYMMDDNNNNNN_descriptive_name.sql

# Test locally first
scripts/test_database.sh

# Backup before production deploy
SUPABASE_DB_PASSWORD=... SUPABASE_ACCESS_TOKEN=sbp_... \
scripts/backup_supabase.sh [backup_folder]
```

### Migration Rules
- **Never edit applied migration**
- **New timestamp**: Next sequential number
- **Idempotent**: Safe to re-run (IF NOT EXISTS, etc.)
- **Test file**: `tests/database/name_test.sql` + add to `test_database.sh`

### Backup
```bash
# Weekly + before every migration
SUPABASE_DB_PASSWORD=... SUPABASE_ACCESS_TOKEN=sbp_... \
scripts/backup_supabase.sh ~/backups/health-pro

# Output: ~/backups/health-pro/YYYY-MM-DD_HH-MM-SS/
#   database.dump (public + private schemas)
#   accounts.sql (auth users)
#   files/ (storage buckets)
```

### Restore
```bash
# 1. New empty Supabase project
# 2. Get Session pooler URL as $DB
# 3. Restore:
psql "$DB" -f accounts.sql
pg_restore --no-owner --no-privileges -d "$DB" database.dump
# "schema public already exists" is expected

# 4. Re-deploy migrations + functions + auth
SUPABASE_PROJECT_REF=<new-ref> SUPABASE_DB_URL=$DB \
scripts/deploy_supabase.sh

# 5. Upload storage files
# Dashboard Storage → upload each files/<bucket>/ folder
# Or: supabase storage cp -r files/<bucket> <bucket>
```

### Daily Jobs (pg_cron)
```sql
-- Check scheduled
SELECT * FROM cron.job;

-- Gym daily maintenance (00:05 Bhutan = 18:05 UTC)
SELECT cron.schedule('gym-daily-maintenance', '5 18 * * *', 'SELECT public.gym_daily_maintenance()');

-- Birthday wishes (08:05 Bhutan = 02:05 UTC)
SELECT cron.schedule('gym-birthday-wishes', '5 2 * * *', 'SELECT public.gym_birthday_wishes()');

-- Coaching nudges (08:15 Bhutan = 02:15 UTC)
SELECT cron.schedule('gym-coaching-nudges', '15 2 * * *', 'SELECT public.gym_coaching_nudges()');
```

## Web Deployment (Cloudflare Pages)

### Automatic (Push to Main)
- **Project**: `myhealthpro` (serves at https://myhealthpro.pages.dev)
- **Trigger**: Push to `main` branch
- **Build**: `bash scripts/build_web.sh`
- **Output**: `apps/health_pro_app/build/web`
- **Env vars**: `SUPABASE_URL`, `SUPABASE_ANON_KEY` (set in Cloudflare dashboard)

### Manual Deploy
```bash
# After deploy_supabase.sh writes env.json
CLOUDFLARE_API_TOKEN=... scripts/deploy_web.sh
```

### Cloudflare Setup (One-Time)
```
1. Cloudflare Dashboard → Workers & Pages → Create application
2. "Continue to Pages" → Import existing Git repository
3. Repository: sporthubs
4. Settings:
   - Production branch: main
   - Framework preset: None
   - Build command: bash scripts/build_web.sh
   - Build output directory: apps/health_pro_app/build/web
   - Environment variables:
     SUPABASE_URL = https://iagqntjaywpdxvoxgfhl.supabase.co
     SUPABASE_ANON_KEY = <anon-key>
5. Custom domain (when ready):
   - Add domain in Pages → Custom domains
   - Update supabase/config.toml: site_url, additional_redirect_urls
   - Re-run deploy_supabase.sh
```

### Build Script (`scripts/build_web.sh`)
```bash
#!/bin/bash
cd apps/health_pro_app
flutter build web --release --dart-define-from-file=env.json
# Output: build/web/
```

### PWA Requirements
- `web/index.html`: Manifest, install prompt handling
- `web/push_sw.js`: Custom service worker (push, no offline cache)
- `web/flutter_bootstrap.js`: Loads app without Flutter's SW
- **Icons/Splash**: Generated from brand (see Brand Assets)

## Mobile Deployment

### Android
```bash
# 1. Release signing key (one-time setup)
keytool -genkey -v -keystore ~/keys/health-pro-release.jks \
  -keyalg RSA -keysize 2048 -validity 10000 -alias release

# 2. android/key.properties (gitignored)
storePassword=...
keyPassword=...
keyAlias=release
storeFile=../keys/health-pro-release.jks

# 3. Build
cd apps/health_pro_app
flutter build appbundle --release --dart-define-from-file=env.json
# Output: build/app/outputs/bundle/release/app-release.aab

# 4. Upload to Google Play Console
```

### iOS
```bash
# 1. Xcode setup
# - Open ios/Runner.xcworkspace
# - Set Team (Signing & Capabilities)
# - Bundle ID: bt.healthpro.app
# - Push Notifications capability
# - Background Modes: Remote notifications

# 2. App Store Connect
# - Create app: bt.healthpro.app
# - Privacy policy URL required

# 3. Build
cd apps/health_pro_app
flutter build ipa --release --dart-define-from-file=env.json
# Or: flutter build ios --release --no-codesign → Archive in Xcode

# 4. Upload via Transporter or Xcode
```

### Brand Assets (Required for All)
```bash
# Source: packages/health_pro_core/tool/brand/health-pro-logo.jpeg
# Regenerate all assets:
cd packages/health_pro_core && flutter test tool/brand_images.dart

# Requires: cwebp (brew install webp)
# Outputs: All logo variants, app icons, launch screens, PWA images
# If logo shape changes: Update HealthProLogo.aspectRatio, web/index.html, LaunchScreen.storyboard
```

## Environment-Specific Configuration

### Development
```bash
# Local Supabase (optional)
supabase start
# env.json points to local: http://127.0.0.1:54321
```

### Staging (Preview)
- Cloudflare Pages: Preview deployments for non-main branches
- Separate Supabase project recommended
- Use `SUPABASE_PROJECT_REF` + `SUPABASE_DB_URL` for deploy

### Production
- Supabase: Production project (Singapore, ref: iagqntjaywpdxvoxgfhl)
- Cloudflare Pages: `myhealthpro` project → https://myhealthpro.pages.dev
- Mobile: App Store / Play Store

## Secrets Management

### Supabase Secrets (Edge Functions)
```bash
# Set via deploy script (env vars) or manually
supabase secrets set VAPID_PUBLIC_KEY=...
supabase secrets set VAPID_PRIVATE_KEY=...
supabase secrets set FCM_SERVICE_ACCOUNT="$(cat ~/keys/health-pro-firebase.json)"
supabase secrets set CLOUDFLARE_ACCOUNT_ID=...
supabase secrets set CLOUDFLARE_AI_TOKEN=...
supabase secrets set SMTP_HOST=... SMTP_USER=... SMTP_PASS=... SMTP_FROM=...
supabase secrets set GOOGLE_CLIENT_ID=... GOOGLE_CLIENT_SECRET=...
# Supplier tokens
supabase secrets set SUPPLIER_MY_SUPPLIER_TOKEN=...
```

### Local Secrets (Never Commit)
- `apps/health_pro_app/env.json` (gitignored)
- `android/key.properties` (gitignored)
- `deploy.local.sh` (gitignored, user's deploy tokens)
- Firebase service account JSON (never in repo)
- VAPID keys (never in repo)

### Rotation
- **VAPID keys**: NEVER rotate (all devices would need re-opt-in)
- **FCM service account**: Rotate in Firebase → update secret → redeploy
- **SMTP password**: Rotate in provider → update secret → redeploy
- **Cloudflare AI token**: Rotate in Cloudflare → update secret → redeploy
- **Google OAuth secret**: Rotate in Google Cloud → update secret → redeploy

## Post-Deploy Verification

### Supabase
- [ ] Migrations applied (check `supabase_migrations` table)
- [ ] Edge Functions deployed (Dashboard → Functions)
- [ ] Auth config updated (Dashboard → Auth → Settings)
- [ ] `env.json` written locally
- [ ] Daily jobs scheduled (`SELECT * FROM cron.job`)

### Web
- [ ] https://myhealthpro.pages.dev loads
- [ ] PWA install works (Chrome/Edge → Install)
- [ ] Sign-in works (email + code)
- [ ] Push opt-in works (requires VAPID secrets)
- [ ] Google OAuth works (requires Google secrets)

### Mobile
- [ ] Android: Install APK/AAB → sign in → push works (requires FCM)
- [ ] iOS: TestFlight → sign in → push works (requires FCM + APNs)

### End-to-End
- [ ] Register member → QR card → check-in
- [ ] Join request flow
- [ ] Online payment flow
- [ ] Class booking → email notification
- [ ] Ask AI (staff + public)

## Rollback Procedures

### Supabase Migration Rollback
- **No automatic rollback**: Migrations are forward-only
- **Fix**: Create new migration that reverses changes
- **Backup restore**: Use `backup_supabase.sh` output + restore procedure

### Web Rollback
- Cloudflare Pages: Deploy previous build from dashboard
- Or: `git revert` commit → push to main

### Mobile Rollback
- App Store: Submit previous version
- Play Store: Rollback to previous release in Play Console

## Monitoring

### Supabase Dashboard
- **Database**: Connections, queries, size
- **Auth**: Sign-ups, sign-ins, MFA
- **Edge Functions**: Invocations, errors, logs
- **Storage**: Usage, bandwidth
- **Realtime**: Connections, messages
- **pg_cron**: Job runs, errors

### Cloudflare Pages
- **Builds**: Success/failure, duration
- **Requests**: Bandwidth, cache hit ratio
- **Functions**: If using Workers

### Mobile
- **Play Console**: Crashes, ANRs, vitals
- **App Store Connect**: Crashes, metrics
- **Firebase Crashlytics**: If integrated (not currently)

## Related Documentation
- `DEVELOPMENT_GUIDELINES.md` - Local development
- `API_OVERVIEW.md` - Edge Functions details
- `NOTIFICATIONS.md` - Push deployment
- `EMAIL.md` - Email deployment
- `EXTERNAL_INTEGRATIONS.md` - AI, FCM, Google OAuth
- `SECURITY_GUIDELINES.md` - Secrets management