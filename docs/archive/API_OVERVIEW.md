# API Overview - Health Pro

## API Architecture
Health Pro uses **Supabase as the only backend**. There is no separate API server. The Flutter app communicates directly with Supabase using the **anon (publishable) key**. All access control is enforced at the database level via **Row Level Security (RLS)** policies and **SECURITY DEFINER functions**.

## Access Patterns

### 1. Direct Database Access (App → Supabase)
- **Client**: Supabase Flutter SDK (`supabase_flutter`)
- **Auth**: Anon key (in `env.json`, ships with web build)
- **Tables**: Direct reads/writes with RLS policies
- **Functions**: `supabase.rpc('function_name', params)` for SECURITY DEFINER functions

### 2. Edge Functions (App → Supabase Functions → External)
- **Invoke**: `supabase.functions.invoke('function-name', body: {...})`
- **Auth**: Anon key (user's JWT attached automatically)
- **Server-only**: Service role key (never in app)

### 3. Auth (Supabase Auth)
- **Email + 6-digit code**: Custom flow (code chosen by user, emailed via Edge Function)
- **Google OAuth**: Standard Supabase OAuth flow
- **Session**: JWT in Supabase client, auto-refreshed

## Database Functions (SECURITY DEFINER) - Gym Module

### Member Management
```sql
-- Register new member with package and payment
gym_register_member(
  p_venue_id uuid,
  p_person_id uuid,
  p_member_code text,
  p_date_of_joining date,
  p_occupation text,
  p_dzongkhag_id uuid,
  p_gewog_id uuid,
  p_village_id uuid,
  p_emergency_contact text,
  p_blood_group text,
  p_date_of_birth date,
  p_medical_issues text,
  p_photo_url text,
  p_plan_id uuid,
  p_months int,
  p_amount_paid numeric,
  p_offer_id uuid,
  p_discount_amount numeric,
  p_discount_reason text,
  p_received_by uuid
) RETURNS jsonb -- {member_id, subscription_id, payment_id, member_code, qr_token}

-- Renew membership
gym_renew_member(
  p_subscription_id uuid,
  p_plan_id uuid,
  p_months int,
  p_amount_paid numeric,
  p_offer_id uuid,
  p_discount_amount numeric,
  p_discount_reason text,
  p_received_by uuid,
  p_payment_method text DEFAULT 'cash'
) RETURNS jsonb -- {subscription_id, payment_id, new_end_date}

-- Check in member (by QR token or member code)
gym_check_in_member(p_venue_id uuid, p_qr_token text) RETURNS jsonb
gym_check_in_by_code(p_venue_id uuid, p_member_code text) RETURNS jsonb
-- Returns: {checked_in: bool, member_id, name, photo_url, days_left, medical_notes, message}

-- Pause membership
gym_pause_member(p_subscription_id uuid, p_start_date date, p_days int, p_reason text) RETURNS jsonb

-- Resume membership early
gym_resume_member(p_subscription_id uuid) RETURNS jsonb

-- Delete member (soft delete)
gym_delete_member(p_gym_member_id uuid, p_confirmed boolean) RETURNS jsonb
```

### Settings & Configuration
```sql
-- Gym settings (payment QR, reminders, join request handlers)
gym_save_settings(
  p_venue_id uuid,
  p_payment_qr_url text,
  p_reminder_days int[],
  p_join_request_handler text -- 'front_desk' or 'owner_managers'
) RETURNS void

-- Offers & discounts
gym_save_offer(p_venue_id uuid, p_name text, p_type text, p_value numeric, p_is_active boolean) RETURNS uuid

-- Classes
gym_save_class(
  p_venue_id uuid,
  p_name text,
  p_description text,
  p_day_of_week int,
  p_start_time time,
  p_duration_minutes int,
  p_trainer_id uuid,
  p_max_places int,
  p_members_only boolean,
  p_is_active boolean
) RETURNS uuid

-- Class one-date override
gym_class_day_override(
  p_class_id uuid,
  p_date date,
  p_start_time time,
  p_duration_minutes int,
  p_trainer_id uuid,
  p_max_places int,
  p_cancelled boolean,
  p_note text
) RETURNS uuid
```

### Payments
```sql
-- Member claims online payment
gym_claim_payment(
  p_venue_id uuid,
  p_person_id uuid,
  p_plan_id uuid,
  p_months int,
  p_journal_number text,
  p_amount numeric
) RETURNS jsonb -- {claim_id, status}

-- Staff confirms/rejects payment claim
gym_confirm_payment_claim(p_claim_id uuid, p_confirmed_by uuid) RETURNS jsonb
gym_reject_payment_claim(p_claim_id uuid, p_rejection_note text, p_rejected_by uuid) RETURNS jsonb
```

### Trainers
```sql
-- Trainer applies to gym
gym_request_trainer(p_venue_id uuid, p_person_id uuid) RETURNS uuid

-- Gym verifies/declines trainer
gym_decide_trainer(p_trainer_id uuid, p_verified boolean, p_note text, p_decided_by uuid) RETURNS void

-- Trainer attendance
gym_trainer_check_in(p_venue_id uuid, p_qr_token text) RETURNS jsonb
gym_mark_trainer_arrived(p_venue_id uuid, p_trainer_id uuid, p_marked_by uuid) RETURNS jsonb
```

### Inventory
```sql
gym_move_stock(p_item_id uuid, p_move_type text, p_quantity int, p_reason text, p_moved_by uuid) RETURNS void
```

### Enquiries & Join Requests
```sql
gym_save_enquiry(p_venue_id uuid, p_name text, p_phone text, p_email text, p_source text, p_interest text, p_trial_days int, p_follow_up_date date, p_notes text) RETURNS uuid

gym_decline_join_request(p_request_id uuid, p_decline_note text, p_declined_by uuid) RETURNS void
-- Approving is done via gym_register_member with the request's data
```

### Master Data & Admin
```sql
-- Locations (dzongkhag/gewog/village) - managed by masters.manage permission
-- Service types - managed by masters.manage permission
-- Roles & permissions - managed by roles.manage permission
```

### Daily Maintenance (pg_cron)
```sql
gym_daily_maintenance() RETURNS void
-- Expires packages past end_date
-- Sends reminders on gym's reminder_days + last day
-- Closes join requests & enquiries older than 30 days

gym_birthday_wishes() RETURNS void
-- Sends birthday wish notification to members with app + active package

gym_coaching_nudges() RETURNS void
-- Reminds members to log weight (30 days since last measurement)
-- Notifies trainers when member weight hasn't moved toward goal for 3 weeks
```

### Utility Functions
```sql
has_permission(p_key text) RETURNS boolean
-- Checks if current user (Health Pro team) has platform permission

has_venue_permission(p_venue_id uuid, p_key text) RETURNS boolean
-- Checks if current user has venue permission at given venue

role_permission_keys(p_role_id uuid) RETURNS text[]
-- Returns all permission keys for a role (including org overrides)

my_venues() RETURNS SETOF venues
-- Returns venues current user has access to

organisation_roles(p_organisation_id uuid) RETURNS SETOF roles
-- Returns roles for an organisation (platform + custom)

gym_price_ranges() RETURNS TABLE(venue_id uuid, min_price numeric, max_price numeric)
-- Calculates price ranges from active plans

gym_package_price(p_plan_id uuid, p_months int) RETURNS numeric
-- Calculates package price for given months

gym_register_account_members() RETURNS void
-- Migrates legacy account-based members to gym_members table

gym_check_in_account(p_venue_id uuid, p_account_id uuid) RETURNS jsonb
-- Legacy account QR check-in

gym_person_details(p_person_id uuid) RETURNS jsonb
-- Returns person details for "Add to this gym" flow

gym_audit_log() -- Trigger function, not called directly
```

## Edge Functions

### ask-ai (Gym Staff AI Assistant)
**Endpoint**: `POST /functions/v1/ask-ai`
**Auth**: User JWT (must have gym staff role at venue)
**Rate Limit**: 25 questions/person/Bhutan day (tracked in `ai_questions`)

**Request**:
```json
{
  "question": "busiest hours this month?",
  "venueId": "uuid",
  "conversationHistory": [
    {"role": "user", "content": "previous question"},
    {"role": "assistant", "content": "previous answer"}
  ]
}
```

**Response**:
```json
{
  "type": "chart|list|howto",
  "reportKey": "visits_by_hour",
  "periodDays": 30,
  "memberName": null,
  "howTo": null,
  "pageRoute": "/gyms/<id>/manage/reports"
}
```

**Logic**: AI decides which report answers the question. App executes report and renders chart/list.

### ask-health-pro (Public AI Assistant)
**Endpoint**: `POST /functions/v1/ask-health-pro`
**Auth**: Service role (invoked by anon user via pg_net trigger)
**Rate Limits**:
- 15/day per signed-in account
- 15/day per IP hash (unsigned)
- 150/day total from all unsigned visitors

**Request**:
```json
{
  "question": "Gyms in Paro?",
  "conversationHistory": [...]
}
```

**Response**: Same format as ask-ai, but reports are public (gym lists, how-tos).

### send-push (Push Notifications)
**Endpoint**: `POST /functions/v1/send-push` (invoked via pg_net trigger on `notifications` insert)
**Auth**: Service role
**Trigger**: `AFTER INSERT ON notifications` → `pg_net` POST to function

**Payload** (from trigger):
```json
{
  "notificationId": "uuid",
  "personId": "uuid",
  "title": "string",
  "body": "string",
  "data": {"route": "/gyms/...", "type": "join_request"}
}
```

**Function Logic**:
1. Claims notification (`push_claim_notification`) - ensures sent once
2. Gets person's devices from `push_devices`
3. Sends Web Push (VAPID + aes128gcm) to web endpoints
4. Sends FCM (HTTP v1) to Android/iOS devices
5. Removes devices where push service returns "gone"

**Secrets Required**:
- `VAPID_PUBLIC_KEY`, `VAPID_PRIVATE_KEY` (Web Push)
- `FCM_SERVICE_ACCOUNT_FILE` (Firebase service account JSON)

### send-email (Class Emails)
**Endpoint**: `POST /functions/v1/send-email` (invoked via pg_net trigger on `email_outbox` insert)
**Auth**: Service role
**Trigger**: `AFTER INSERT ON email_outbox` → `pg_net` POST to function

**Function Logic**:
1. Claims emails (takes nothing from caller)
2. Sends via SMTP (TLS port 465 only)
3. Retries failed (3 tries, 2 days)
4. Clears emails > 30 days

**SMTP Config** (deploy-time secrets):
- `SMTP_HOST`, `SMTP_USER`, `SMTP_PASS`, `SMTP_FROM`, `SITE_URL`

### delete-account
**Endpoint**: `POST /functions/v1/delete-account`
**Auth**: User JWT
**Action**: Deletes auth user + profile + person + all related data (cascades)

### admin-users
**Endpoint**: `POST /functions/v1/admin-users`
**Auth**: User JWT (requires `users.manage` permission)
**Actions**: Create user, update roles, disable/enable account

### draft-plan (AI Draft Plans)
**Endpoint**: `POST /functions/v1/draft-plan`
**Auth**: User JWT (trainer or staff with gym.members)
**Rate Limit**: 10 drafts/day per person
**Request**:
```json
{
  "memberId": "uuid",
  "type": "workout|diet",
  "goal": "weight_loss|muscle_gain|...",
  "measurements": {...},
  "foods": [...]  -- for diet
}
```
**Response**: Drafted plan text to fill form

### supplier-catalog
**Endpoint**: `POST /functions/v1/supplier-catalog`
**Auth**: User JWT (requires gym.inventory)
**Request**:
```json
{
  "supplierId": "uuid",
  "query": "search term"
}
```
**Response**: Items from supplier API (normalized shape)
**Adapters**: `catalog.ts` with `catalogUrl` and `read()` per supplier kind

## Authentication Flow

### Email + 6-Digit Code (Custom)
1. **Sign up**: Email → Edge Function sends 6-digit code → User enters code → Account created with chosen code
2. **Sign in**: Email + chosen 6-digit code
3. **Forgot code**: Email → Edge Function sends new 6-digit code → User chooses new code
4. **Admin-created accounts**: Start with code `123456`, user must change on first sign-in
5. **Legacy accounts** (pre-code): Run `default_code_for_old_users.sql` → starts them on `123456`

### Google OAuth
1. User taps "Continue with Google"
2. Supabase OAuth flow → Google consent → callback to Supabase
3. Existing Gmail → signs into existing account
4. New Gmail → creates account + profile with Google name
5. Phone number asked once (skippable, stored as `phone_asked` in user metadata)
6. Google users have no 6-digit code until they use "Forgot code?"

### Install App (PWA)
- **Android/Chrome/Edge**: `beforeinstallprompt` → browser install dialog
- **iOS**: Shows manual steps (Share → Add to Home Screen)
- Required for web push on iOS (iOS 16.4+)

## Real-time / Notifications

### In-App Notifications
- Table: `notifications` (person_id, title, body, data, read_at)
- Bell icon at top of every page
- RLS: Person sees only own notifications

### Push Notifications
- Trigger: `AFTER INSERT ON notifications` → `pg_net` → `send-push` Edge Function
- Web Push: VAPID + RFC 8291 encryption (WebCrypto)
- Native: FCM HTTP v1 API
- Devices: `push_devices` table (endpoint/FID, platform)
- Signing out removes device tokens for that device

### Class Emails
- Trigger: `AFTER INSERT ON gym_class_bookings` / class changes → inserts into `private.email_outbox` → `pg_net` → `send-email`
- Sent to: Account email OR member email from desk
- Template: Class details, gym info, map link, phone

## Error Handling

### App Errors (Client)
- Unhandled errors → `report_app_error` RPC → `app_errors` table
- Admin views under Admin → App errors (permission: `errors.view`)
- Rate limited: once per kind per run, max 10, clears after 90 days unseen

### Edge Function Errors
- Logged in Supabase Dashboard → Edge Functions → Logs
- AI functions log token usage per question

## Rate Limits & Quotas

| Resource | Limit |
|---|---|
| Ask AI (gym staff) | 25 questions/person/Bhutan day |
| Ask AI (public signed-in) | 15 questions/account/day |
| Ask AI (public unsigned) | 15 questions/IP hash/day, 150 total/day |
| Draft Plan | 10 drafts/person/day |
| Cloudflare Workers AI | 10,000 neurons/day (shared all gyms) |
| Supabase Free Tier | Email: few/hour; DB: 500MB; Functions: 2M invocations |

## Important Notes

1. **No REST API** - App uses Supabase client directly
2. **RLS is the access control** - No API gateway, no middleware
3. **Service role key ONLY in Edge Functions** - Never in app, never in migrations
4. **Migrations are the schema source** - `supabase/migrations/*.sql`
5. **Timezone**: All dates/times are Bhutan (Asia/Thimphu)
6. **Package expiry**: Both ends inclusive, same date N months later
7. **QR tokens**: `healthpro:member:<token>` (person), `sportshub:gym-member:<token>` (legacy gym), `sportshub:member:<account_id>` (legacy account)