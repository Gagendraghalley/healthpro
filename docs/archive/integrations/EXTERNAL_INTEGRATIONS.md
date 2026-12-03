# External Integrations

## Overview
Health Pro integrates with several external services via Supabase Edge Functions. All external calls go through Edge Functions (service role key) - the Flutter app never calls external APIs directly.

## Cloudflare Workers AI (Ask AI & Draft Plan)

### Purpose
- **Ask AI (Gym staff)**: `ask-ai` Edge Function - operational questions about gym data
- **Ask AI (Public)**: `ask-health-pro` Edge Function - general Health Pro questions
- **Draft Plan**: `draft-plan` Edge Function - AI-drafted workout/diet plans

### Model
- **Model**: `@cf/meta/llama-3.3-70b-instruct-fp8-fast` (JSON mode)
- **Provider**: Cloudflare Workers AI
- **Cost**: Free tier = 10,000 neurons/day (shared across all gyms)
- **Paid**: $0.011 per 1,000 neurons above free tier

### Architecture
```
App sends question + conversation history
         ↓
Edge Function (ask-ai or ask-health-pro)
         ↓
Database: ai_take_question / ai_take_public_question (rate limiting)
         ↓
Cloudflare Workers AI API (JSON mode)
         ↓
AI returns: {type, reportKey, periodDays, memberName, howTo, pageRoute}
         ↓
App executes report with user's permissions
         ↓
Renders chart/list/how-to
```

### Privacy
- **Only question text** leaves Health Pro
- **Member data NEVER sent** to AI
- **Medical notes, photos, phone** never leave
- **Public chat warns**: "Don't type personal details"
- **Staff questions**: May contain member names (staff typed)

### Rate Limits
| User Type | Limit |
|---|---|
| Gym staff (ask-ai) | 25 questions/person/Bhutan day |
| Signed-in public (ask-health-pro) | 15 questions/account/day |
| Unsigned public (ask-health-pro) | 15 questions/IP hash/day, 150 total/day |

### Setup
```bash
# 1. Cloudflare Dashboard → AI → Workers AI → Use REST API
# 2. Create Workers AI API Token
# 3. Copy Account ID
# 4. Deploy:
CLOUDFLARE_ACCOUNT_ID=... CLOUDFLARE_AI_TOKEN=... \
SUPABASE_ACCESS_TOKEN=sbp_... SUPABASE_DB_PASSWORD=... \
scripts/deploy_supabase.sh
```

### Model Override
```bash
# Optional: Different JSON-mode model
supabase secrets set CLOUDFLARE_AI_MODEL=@cf/meta/llama-3.1-70b-instruct
```

### Monitoring
- **Logs**: Supabase Dashboard → Edge Functions → ask-ai/ask-health-pro/draft-plan → Logs
- **Token usage**: Logged per question
- **Free tier reset**: 00:00 UTC (6am Bhutan)

## Firebase Cloud Messaging (Push Notifications)

### Purpose
Native push notifications for Android and iOS apps.

### Architecture
```
send-push Edge Function
         ↓
FCM HTTP v1 API
         ↓
Firebase project → Android/iOS apps
         ↓
Device receives push
```

### Setup
```bash
# 1. Firebase Console → Project Settings → Your apps
# 2. Add Android app (package: bt.healthpro.app)
# 3. Add iOS app (bundle: bt.healthpro.app)
# 4. Download service account key (JSON)
# 5. Deploy:
FCM_SERVICE_ACCOUNT_FILE=~/keys/health-pro-firebase.json \
SUPABASE_ACCESS_TOKEN=sbp_... SUPABASE_DB_PASSWORD=... \
scripts/deploy_supabase.sh
```

### Required env.json Fields (Mobile Apps)
```json
{
  "FIREBASE_PROJECT_ID": "...",
  "FIREBASE_SENDER_ID": "...",
  "FIREBASE_ANDROID_API_KEY": "...",
  "FIREBASE_ANDROID_APP_ID": "...",
  "FIREBASE_IOS_API_KEY": "...",
  "FIREBASE_IOS_APP_ID": "..."
}
```

### Android Setup
- **Package**: `bt.healthpro.app`
- **Intent filter**: `bt.healthpro.app://login-callback` (for Google OAuth)
- **Notification channel**: `health_pro` (pop-up + sound)
- **Icon**: `drawable-*/ic_notification.png` (brand blue tint)
- **MainActivity.kt**: Creates channel

### iOS Setup
- **Bundle ID**: `bt.healthpro.app`
- **Push Notifications capability**: `Runner/Runner.entitlements`
- **Background modes**: Remote notifications
- **APNs key**: Apple Developer → Keys → APNs → upload .p8 to Firebase
- **Team ID + Key ID**: In Firebase → Cloud Messaging → Apple app configuration
- **Xcode**: Signs App Store builds as production

### Without FCM
- Phone apps keep notifications in-app only
- No push delivery to native apps
- Web push still works independently

## Google OAuth

### Purpose
"Continue with Google" sign-in/sign-up on web, Android, iOS.

### Architecture
```
User clicks "Continue with Google"
         ↓
Supabase OAuth flow (web client)
         ↓
Google consent
         ↓
Callback to Supabase
         ↓
Account linked/created
         ↓
Deep link back to app
```

### Setup
```bash
# 1. Google Cloud Console → OAuth consent screen
#    - External, App name: Health Pro
#    - Logo, support email, privacy policy, terms URLs
#    - Scopes: email, profile, openid ONLY
#
# 2. Credentials → Create OAuth client ID → Web application
#    - Authorized JS origins: https://myhealthpro.pages.dev, http://localhost:3000
#    - Authorized redirect URIs: https://<project>.supabase.co/auth/v1/callback
#
# 3. Deploy:
GOOGLE_CLIENT_ID=....apps.googleusercontent.com GOOGLE_CLIENT_SECRET=GOCSPX-... \
SUPABASE_ACCESS_TOKEN=sbp_... SUPABASE_DB_PASSWORD=... \
scripts/deploy_supabase.sh
```

### Deep Linking
- **Web client used for ALL platforms** (no Android/iOS clients in Google Cloud)
- **Android**: `AndroidManifest.xml` intent filter for `bt.healthpro.app://login-callback`
- **iOS**: `Info.plist` URL type for `bt.healthpro.app`
- **Flutter deep linking**: Disabled (web client handles callback)
- **Result**: Page user left stays open, sends them on after OAuth

### Apple Requirement
- **App Store Guideline 4.8**: "Sign in with Apple" required next to other sign-in services
- **Implementation**: Add "Continue with Apple" button alongside Google
- **Timeline**: Before App Store submission

## OpenStreetMap (Venue Maps)

### Purpose
- Venue profile maps
- Gym list "Near me" map
- Directions (opens Google Maps)

### Implementation
- **Tiles**: OpenStreetMap free tiles (no API key)
- **Attribution**: Required (shown in map corner)
- **Component**: `venue_map.dart` with `MapTiles` class
- **Directions**: `https://www.google.com/maps/dir/?api=1&destination=<lat>,<lng>`

### Limitations
- **Usage policy**: Apps should not send heavy traffic
- **For scale**: Migrate to tile service (MapTiler, Stadia Maps - free tiers)
- **Migration**: Change `MapTiles` in `venue_map.dart`

## Supplier Catalog (DummyJSON Test)

### Purpose
View-only access to supplier inventory systems.

### Current State
- **Test supplier**: DummyJSON public API (sports accessories, USD)
- **Edge Function**: `supplier-catalog` (proxy)
- **App**: View-only (`SupplierScreen`) - "View in <supplier>" opens supplier's system
- **No purchasing**: Orders placed in supplier's own system

### Architecture
```
App → supplier-catalog Edge Function → Supplier API
         ↓
Normalized response: {id, name, price, stock, image, ...}
         ↓
App displays in SupplierScreen
```

### Adding Real Supplier
```typescript
// 1. Add adapter in supabase/functions/supplier-catalog/catalog.ts
export const mySupplierAdapter: SupplierAdapter = {
  apiKind: 'my_supplier',
  catalogUrl: 'https://api.supplier.com',
  async read(query) {
    const response = await fetch(`${this.catalogUrl}/search?q=${query}`, {
      headers: { Authorization: `Bearer ${Deno.env.get('SUPPLIER_MY_SUPPLIER_TOKEN')}` }
    });
    return normalizeResponse(await response.json());
  }
};

// 2. Migration: Add to inventory_suppliers
INSERT INTO inventory_suppliers (name, website, api_url, api_kind, is_active)
VALUES ('My Supplier', 'https://supplier.com', 'https://api.supplier.com', 'my_supplier', true);

-- Disable test supplier
UPDATE inventory_suppliers SET is_active = false WHERE api_kind = 'dummyjson';

// 3. Secret for API key
supabase secrets set SUPPLIER_MY_SUPPLIER_TOKEN=...

// 4. Deploy
scripts/deploy_supabase.sh
```

### Adapter Interface
```typescript
interface SupplierAdapter {
  apiKind: string;
  catalogUrl: string;
  read(query: string): Promise<SupplierItem[]>;
}

interface SupplierItem {
  id: string;
  name: string;
  price: number;        // In supplier's currency
  currency: string;     // e.g., 'USD', 'BTN'
  stock: number;
  imageUrl?: string;
  category?: string;
  description?: string;
}
```

## WhatsApp Integration (Sharing Only)

### Purpose
- Member QR card sharing
- Receipt sharing
- Reminder messages (desk initiates)
- Birthday wishes (desk initiates)

### Implementation
- **No API**: Uses `wa.me` links (web) / native share sheet (mobile)
- **Pre-filled message**: App constructs message, user taps to send
- **Tracking**: `gym_member_messages` logs each share (type, sent_at, sent_by)
- **Deduplication**: "Reminded yesterday" for 7 days

### Message Templates
| Type | Template |
|---|---|
| QR Card | "Hi [Name], here's your Health Pro membership card for [Gym]: [QR Image/Link]" |
| Receipt | "Receipt for [Package] at [Gym]: Nu. [Amount] on [Date]. Receipt #[No]" |
| Renewal Reminder | "Hi [Name], your [Package] at [Gym] ends on [Date]. Renew to continue!" |
| Birthday Wish | "Happy Birthday [Name]! 🎉 From [Gym]" |

## Google Maps (Directions Only)

### Purpose
"Directions" button on venue map → opens Google Maps with destination.

### Implementation
```dart
// venue_map.dart
final url = 'https://www.google.com/maps/dir/?api=1&destination=${venue.lat},${venue.lng}';
await launchUrl(Uri.parse(url));
```

### No API Key Required
- Uses web Google Maps (no key needed for directions)
- Opens in browser (web) or Google Maps app (mobile)

## Bhutan-Specific Integrations

### BRECSA Location Data
- **Source**: BRECSA service (`tbl_dzongkhag`, `tbl_gewog`, `tbl_chiwog`)
- **Migration**: `20261108000002_master_locations_data.sql` (cleaned data)
- **Hierarchy**: 20 Dzongkhags → 216 Gewogs/Thromdes → 4,499 Villages/Chiwogs
- **Usage**: Address forms (LocationFields widget), venue registration
- **Never deleted**: Turned off only

### Bhutan Timezone
- **Timezone**: Asia/Thimphu (UTC+6)
- **Daily jobs**: Scheduled at UTC equivalents (00:05, 08:05, 08:15 Bhutan)
- **Package dates**: Date-only, Bhutan dates
- **Check-in timestamps**: Timestamptz (stored as UTC, displayed in Bhutan)

## Monitoring & Logs

### Edge Function Logs
```
Supabase Dashboard → Edge Functions → [function-name] → Logs
```

### Key Functions to Monitor
| Function | What to Watch |
|---|---|
| `ask-ai` | Token usage, errors, rate limit hits |
| `ask-health-pro` | Visitor usage, token usage, rate limits |
| `draft-plan` | Usage per trainer, errors |
| `send-push` | Delivery success/failure, device cleanup |
| `send-email` | SMTP errors, queue backlog, retries |
| `supplier-catalog` | API errors, response times |
| `admin-users` | Permission errors, user creation failures |
| `delete-account` | Cascade deletion errors |

### Database Function Logs
- `gym_daily_maintenance` - Check `cron.job_run_details`
- `gym_birthday_wishes` - Check notifications created
- `gym_coaching_nudges` - Check notifications created
- `ai_take_question` - Rate limit enforcement

## Related Documentation
- `services/GYM_MEMBERSHIP.md` - Ask AI, Supplier catalog in gym module
- `services/CORE_PLATFORM.md` - Push, Email, Assistant in core
- `API_OVERVIEW.md` - All Edge Functions
- `NOTIFICATIONS.md` - Push notification details
- `EMAIL.md` - Email integration details
- `DEPLOYMENT_GUIDELINES.md` - Deployment with secrets
- `SECURITY_GUIDELINES.md` - External integration security