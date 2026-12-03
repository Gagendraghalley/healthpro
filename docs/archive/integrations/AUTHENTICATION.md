# Authentication Integration

## Overview
Health Pro uses a custom authentication system built on Supabase Auth:
- **Primary**: Email + 6-digit code (chosen by user)
- **Secondary**: Google OAuth
- **No passwords**: Only codes or Google
- **PWA Install**: Integrated into auth flow

## Sign-Up Flow

### Email + Code (Primary)
```
1. User enters email on Sign Up screen
2. Edge Function sends 6-digit code to email
3. User enters code → account created in Supabase Auth
4. User chooses personal 6-digit code for future sign-ins
   - OR skips → uses emailed codes each time
5. Profile created in `profiles` table
6. Person record created in `people` table (if new email)
6. Universal QR token generated: `healthpro:member:<random_token>`
```

### Admin-Created Accounts
```
1. Admin → Users → New User (or venue Staff → Add Staff → Make Account)
2. Account created via `admin-users` Edge Function
3. Starts with code `123456`
4. User must change code on first sign-in ("Choose your 6-digit code")
5. Role assigned via `user_roles` (team) or `venue_staff` (venue)
```

### Legacy Accounts (Pre-Code Era)
```
- Accounts created before 6-digit code system have no code
- Run `supabase/default_code_for_old_users.sql` once
- Sets their code to `123456` (same as admin-created)
- They change it on first sign-in
```

## Sign-In Flow

### Email + Personal Code
```
1. User enters email + their chosen 6-digit code
2. Supabase Auth validates
3. JWT issued → auto-attached to Supabase client
4. Push opt-in prompt (once per session, "Not now" = 2 weeks)
5. Redirect to intended page or /home
```

### Emailed Code (Fallback)
```
1. User clicks "Email me a code instead"
2. Edge Function sends new 6-digit code
3. User enters code → signed in
4. Can then choose personal code for future
```

### Forgot Code
```
1. User clicks "Forgot code?" on sign-in
2. Enters email
3. Edge Function sends new 6-digit code
4. User enters code → prompted to choose new personal code
```

### Google OAuth
```
1. User clicks "Continue with Google" (button hidden until configured)
2. Supabase OAuth flow → Google consent
3. Callback to Supabase → auth user created/linked
4. Existing Gmail → signs into existing account
5. New Gmail → creates account + profile with Google name
6. Phone number asked once (skippable, stored in user metadata)
7. Google users have NO 6-digit code until they use "Forgot code?"
```

## Account Linking (Person + Account)

### Universal Person Model
- **`people` table**: Everyone Health Pro knows (with or without account)
- **Universal QR**: `healthpro:member:<token>` works at all venues
- **Account linking**: By **email only** (never phone - not verified)

### Linking Flow
```
1. User signs in with account (email + code/Google)
2. First time QR needed → `my_person` function called
3. Function finds `people` records with same email
4. ONLY links if account has **confirmed** that email
5. Links account to person → universal QR works
6. If desk registered person with same email → membership appears in My Services
```

### Why Email Only?
- Phone numbers are **not verified** (anyone can enter any phone)
- Matching on phone would allow account takeover
- Email is verified via Supabase Auth + code flow

## Session Management

### JWT Handling
- Supabase client manages JWT automatically
- Auto-refresh before expiry
- Attached to all database/Edge Function calls

### Sign-Out
```
1. User clicks Sign Out in account menu
2. Supabase Auth signOut()
3. Push device tokens removed for THIS device
4. Prevents shared-device notification leaks
5. Redirect to Welcome page
```

### Device-Specific Push
- Push tokens stored per device in `push_devices`
- Sign-out only removes current device's tokens
- Other devices keep push enabled

## PWA Install Integration

### Install Prompt
- **Android/Chrome/Edge**: `beforeinstallprompt` event → browser install dialog
- **iOS**: Manual steps shown (Share → Add to Home Screen)
- **Sign-in page**: "Install app" button
- **Once installed**: Button hides

### Web Push Requirement
- **iOS 16.4+**: Web push ONLY works in installed PWA
- **Notifications page**: Shows "Install app first" if not installed
- **Install flow**: Required for push on iOS

## Edge Functions for Auth

### send-email (Code Delivery)
- Used for: Sign-up code, Forgot code, Admin user creation
- SMTP required for production (Supabase free tier limited)
- Template: `supabase/templates/code.html` (shows 6-digit code)

### admin-users
- Creates users, assigns roles, disables/enables accounts
- Requires `users.manage` permission
- Runs role changes as requester (DB rules enforce permission checks)

### delete-account
- User deletes own account
- Cascades: auth user → profile → person → all related data
- Requires user JWT (self-only)

## Security Considerations

### Rate Limiting
- Supabase Auth built-in rate limits on auth endpoints
- Code emails: Edge Function respects provider limits

### Code Security
- 6-digit code = 1,000,000 combinations
- Rate limited by email sending
- Personal code chosen by user (not random)

### Google OAuth Security
- Scopes: `email`, `profile`, `openid` only
- Authorized origins: `https://myhealthpro.pages.dev` + `http://localhost:3000`
- Redirect URI: `https://<project>.supabase.co/auth/v1/callback`
- Same web client for all platforms (no Android/iOS clients)

### Account Takeover Prevention
- Email verification required for person linking
- Phone never used for linking
- Admin user creation runs as requester (permission checks apply)
- Super admin required to create another super admin

## Configuration

### Supabase Auth Settings (`supabase/config.toml`)
```toml
[auth]
# Email settings
enable_signup = true
enable_email_signin = true
email_template_subject = "Your Health Pro code"
email_template_content = "..."
# 6-digit code template uses supabase/templates/code.html

# Google OAuth (when enabled)
[auth.external.google]
enabled = true
client_id = "....apps.googleusercontent.com"
secret = "GOCSPX-..."

# Additional redirect URLs for deep linking
additional_redirect_urls = [
  "https://myhealthpro.pages.dev/**",
  "http://localhost:3000/**",
  "bt.healthpro.app://login-callback"
]
```

### Deploy-Time Secrets
```bash
# SMTP for code emails (required for production)
SMTP_HOST=smtp.gmail.com
SMTP_USER=you@gmail.com
SMTP_PASS=your-app-password
SMTP_FROM='Health Pro <you@gmail.com>'
SITE_URL=https://myhealthpro.pages.dev

# Google OAuth (when enabling)
GOOGLE_CLIENT_ID=....apps.googleusercontent.com
GOOGLE_CLIENT_SECRET=GOCSPX-...
```

### Mobile Deep Linking
- **Android**: `AndroidManifest.xml` intent filter for `bt.healthpro.app://login-callback`
- **iOS**: `Info.plist` URL type for `bt.healthpro.app`
- **Flutter deep linking**: Disabled (uses web client for all platforms)
- **Result**: Page user left stays open, sends them on after OAuth

## Testing

### Test Accounts (`supabase/test_users.sql`)
| Account | Role | Code |
|---|---|---|
| test.superadmin@example.com | Super admin | 123456 |
| test.admin@example.com | Administrator | 123456 |
| test.owner@example.com | Owner (Test Gym) | 123456 |
| test.manager@example.com | Manager | 123456 |
| test.frontdesk@example.com | Front desk | 123456 |
| test.trainer@example.com | Trainer | 123456 |
| test.member@example.com | Member (3mo Monthly) | 123456 |

### Test Scenarios
1. Sign up new member → choose code → sign in
2. Sign up new trainer → choose code → sign in
3. Admin creates user → user signs in with 123456 → changes code
4. Google sign-in (new email) → phone asked → no code until "Forgot code?"
5. Google sign-in (existing email) → signs into existing account
6. Forgot code flow
7. Install app (Android/Chrome/Edge vs iOS)
8. Push opt-in prompt after sign-in
9. Sign out removes device push tokens
10. Person linking: desk registers with email → user signs up with same email → membership appears

## Related Documentation
- `services/CORE_PLATFORM.md` - Auth module in core platform
- `services/GYM_MEMBERSHIP.md` - Member registration uses auth
- `API_OVERVIEW.md` - Auth Edge Functions
- `SECURITY_GUIDELINES.md` - Auth security details