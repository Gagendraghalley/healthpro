# Security Guidelines - Health Pro

## Overview
Health Pro follows a **defense-in-depth** approach with security enforced at multiple layers:
1. **Database**: Row Level Security (RLS) on every table
2. **Functions**: SECURITY DEFINER functions for privileged operations
3. **Edge Functions**: Service-role key only in server-side functions
4. **Application**: Permission checks via `access.can()` and `has_venue_permission()`

## Authentication

### Sign-In Methods
1. **Email + 6-Digit Code** (Primary)
   - User chooses their own 6-digit code on sign-up
   - Code sent via email (SMTP required for production)
   - "Forgot code?" flow sends new code to email
   - Admin-created accounts start with `123456` (must change on first sign-in)

2. **Google OAuth** (Optional)
   - Enabled via Google Cloud Console + Supabase config
   - Same account as email+code (linked by email)
   - Phone number asked once (skippable, stored in user metadata)
   - Google users have no 6-digit code until they use "Forgot code?"

### Account Security
- **No passwords** - only 6-digit codes or Google OAuth
- **Supabase Auth** handles sessions, JWTs, refresh tokens
- **JWT** attached automatically to all Supabase client calls
- **Service role key** NEVER in app - only in Edge Functions

### Session Management
- Signing out revokes session and removes push device tokens for that device
- Shared device protection: push notifications turned off on sign-out
- No explicit session timeout (relies on Supabase defaults)

## Authorization

### Two Permission Scopes

#### 1. Health Pro Team (Platform Level)
Managed via `user_roles` table:
| Permission | Description |
|---|---|
| `users.manage` | Create/disable users, assign team roles |
| `roles.manage` | Manage roles & permissions (platform + org) |
| `masters.manage` | Manage master data (locations, service types) |
| `venues.verify` | Approve/reject venue registrations |
| `modules.manage` | Turn modules on/off |
| `organisations.manage` | Create/edit organisations, move venues |

**Roles**: Administrator (all 6), custom team roles

#### 2. Venue Staff (Venue Level)
Managed via `venue_staff` table with `role_id`:
| Permission | Description |
|---|---|
| `venue.edit` | Edit venue profile, settings |
| `venue.staff` | Manage staff at venue |
| `venue.roles` | Manage roles at venue (org-wide) |
| `venue.income` | View payments, income, expenses, profit |
| `gym.members` | Register, edit, delete members |
| `gym.payments` | Take payments, confirm/reject claims |
| `gym.check_in` | Check-in members |
| `gym.plans` | Create/edit packages, offers |
| `gym.register` | Register members (includes payments) |
| `gym.trainers` | Verify trainers, manage attendance |
| `gym.inventory` | Manage inventory, view suppliers |

**Default Roles**: Owner (all), Manager, Front Desk, Trainer

### Role Hierarchy & Inheritance
1. **Health Pro-wide roles** (`roles.organisation_id = null`): Apply to all organisations
2. **Organisation customizations** (`organisation_role_settings`, `organisation_role_permissions`):
   - Can disable platform role at organisation
   - Can grant/revoke specific permissions from platform role
   - "Use Health Pro's" reverts to platform role
3. **Organisation's own roles** (`roles.organisation_id` set): Created by/for organisation
4. **Owner always has everything** at their venues (bypasses permission checks)
5. **Super admins** (`profiles.role = 'admin'`): Can do everything everywhere

### Permission Assignment Rules
- **Nobody can give a permission they don't have**
- Team roles: Only super admins and user managers can make someone a venue Owner
- Venue roles: Can only be given/changed by someone holding ALL permissions in that role
- A venue always keeps at least one Owner
- Disabled role = gives nobody anything
- Disabled account = loses all roles, blocked from sign-in via `admin-users` Edge Function

## Database Security (RLS)

### RLS Enabled on ALL Tables
Every table in `public` schema has `ALTER TABLE ... ENABLE ROW LEVEL SECURITY`

### Policy Patterns

#### Member Access (Own Data)
```sql
-- Member sees only their own memberships
CREATE POLICY "member_own_memberships" ON gym_members
  FOR SELECT USING (
    person_id = (
      SELECT id FROM people WHERE email = (
        SELECT email FROM auth.users WHERE id = auth.uid()
      )
    )
  );
```

#### Staff Access (Permission-Based)
```sql
-- Staff sees members at venues where they have gym.members permission
CREATE POLICY "staff_venue_members" ON gym_members
  FOR SELECT USING (
    venue_id IN (
      SELECT venue_id FROM venue_staff
      WHERE person_id = (SELECT id FROM people WHERE email = (SELECT email FROM auth.users WHERE id = auth.uid()))
      AND has_venue_permission(venue_id, 'gym.members')
      AND (ended_at IS NULL OR ended_at > now())
    )
  );
```

#### Owner Access (Bypass)
```sql
-- Owner sees everything at their venues
CREATE POLICY "owner_all" ON gym_members
  FOR ALL USING (
    venue_id IN (
      SELECT venue_id FROM venue_staff
      WHERE person_id = (SELECT id FROM people WHERE email = (SELECT email FROM auth.users WHERE id = auth.uid()))
      AND role_id IN (SELECT id FROM roles WHERE key = 'owner')
      AND (ended_at IS NULL OR ended_at > now())
    )
  );
```

#### Admin Access (Platform)
```sql
-- Health Pro team with venues.verify sees unverified venues
CREATE POLICY "admin_unverified_venues" ON venues
  FOR SELECT USING (
    verified = false AND has_permission('venues.verify')
  );
```

### Private Schema
- `private.email_outbox` - Email queue, out of app's reach
- Only Edge Functions (service role) can access

## SECURITY DEFINER Functions

### Purpose
Privileged operations that bypass RLS but check permissions explicitly.

### Pattern
```sql
CREATE OR REPLACE FUNCTION public.gym_register_member(...)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER AS $$
BEGIN
  -- 1. Check permission
  IF NOT public.has_venue_permission(p_venue_id, 'gym.register') THEN
    RAISE EXCEPTION 'Permission denied: gym.register required';
  END IF;
  
  -- 2. Validate input
  -- 3. Perform operation (INSERT, UPDATE, etc.)
  -- 4. Return result
  
  RETURN jsonb_build_object('member_id', new_member_id, ...);
END;
$$;

-- Grant to authenticated users (RLS still applies to direct table access)
GRANT EXECUTE ON FUNCTION public.gym_register_member(...) TO authenticated;
```

### Key Functions
| Function | Permission Checked |
|---|---|
| `gym_register_member` | `gym.register` |
| `gym_renew_member` | `gym.payments` |
| `gym_check_in_member` | `gym.check_in` |
| `gym_pause_member` | `gym.payments` |
| `gym_resume_member` | `gym.payments` |
| `gym_delete_member` | `gym.register` + `gym.payments` (if active) |
| `gym_save_settings` | `venue.edit` |
| `gym_save_offer` | `gym.plans` |
| `gym_save_class` | `gym.plans` |
| `gym_confirm_payment_claim` | `gym.payments` |
| `gym_reject_payment_claim` | `gym.payments` |
| `gym_decide_trainer` | `gym.trainers` |
| `gym_move_stock` | `gym.inventory` |
| `has_permission` | N/A (team permission) |
| `has_venue_permission` | N/A (venue permission) |

### Permission Check Functions
```sql
-- Team permission
has_permission(p_key text) RETURNS boolean
-- Checks user_roles → role_permissions for current user

-- Venue permission
has_venue_permission(p_venue_id uuid, p_key text) RETURNS boolean
-- Checks venue_staff → roles → role_permissions + org overrides

-- Role permission keys (includes org customizations)
role_permission_keys(p_role_id uuid) RETURNS text[]
```

## Edge Function Security

### Service Role Key
- **Only in Edge Functions** (Deno runtime)
- Never in Flutter app, never in migrations
- Set as secrets in Supabase Dashboard → Edge Functions → Secrets

### Function-Level Authorization
Each function validates the caller:

#### ask-ai
```typescript
// Called by gym staff
const { data: { user } } = await supabase.auth.getUser();
// Check: user works at venue, 25 questions/day limit
const allowed = await supabase.rpc('ai_take_question', { p_venue_id, p_person_id });
```

#### ask-health-pro
```typescript
// Called by anyone (service role via pg_net)
// Rate limits: 15/day/account, 15/day/IP, 150/day total visitors
const allowed = await supabase.rpc('ai_take_public_question', { p_person_id, p_ip_hash });
```

#### send-push
```typescript
// Triggered by pg_net AFTER INSERT ON notifications
// Claims notification (ensures sent once, only to owner's devices)
const claimed = await supabase.rpc('push_claim_notification', { p_notification_id });
```

#### send-email
```typescript
// Triggered by pg_net AFTER INSERT ON email_outbox
// Takes nothing from caller, sends queued emails
```

#### admin-users
```typescript
// Requires users.manage permission (checked in function)
const { data } = await supabase.rpc('has_permission', { p_key: 'users.manage' });
if (!data) throw new Error('Permission denied');
```

#### delete-account
```typescript
// User can only delete their own account
const { data: { user } } = await supabase.auth.getUser();
// Deletes auth user + cascades to profile, person, etc.
```

### Secrets Management
| Secret | Used By | Purpose |
|---|---|---|
| `VAPID_PUBLIC_KEY`, `VAPID_PRIVATE_KEY` | `send-push` | Web Push VAPID signing |
| `FCM_SERVICE_ACCOUNT_FILE` | `send-push` | Firebase Admin SDK for FCM |
| `SMTP_HOST`, `SMTP_USER`, `SMTP_PASS`, `SMTP_FROM` | `send-email` | Email delivery |
| `CLOUDFLARE_ACCOUNT_ID`, `CLOUDFLARE_AI_TOKEN` | `ask-ai`, `ask-health-pro`, `draft-plan` | Cloudflare Workers AI |
| `SUPABASE_DB_PASSWORD` | `deploy_supabase.sh` | Database connection for migrations |

## Data Protection

### Personal Data
- **Minimal collection**: Only what's needed for gym operations
- **Medical issues**: Stored in `gym_members.medical_issues` (RLS protected)
- **Photos**: Stored in Supabase Storage (private buckets), URLs in database
- **QR codes**: Contain ONLY random token (`healthpro:member:<token>`), no personal data

### Data Retention
- **Activity log** (`gym_activity_log`): Immutable, never deleted
- **Notifications**: Kept until read, then `read_at` set
- **Email outbox**: Cleared after 30 days
- **AI questions**: Kept 90 days (who, where, when - not what)
- **Push devices**: Removed when push service returns "gone"
- **App errors**: Cleared after 90 days unseen

### Data Access by Role
| Data | Member | Front Desk | Manager | Owner | Admin |
|---|---|---|---|---|---|
| Own memberships | ✓ | ✓ | ✓ | ✓ | ✓ |
| Other members | ✗ | ✓ | ✓ | ✓ | ✓ |
| Medical notes | Own only | ✓ | ✓ | ✓ | ✓ |
| Payments | Own only | ✓ | ✓ | ✓ | ✓ |
| Income/Expenses | ✗ | ✗ | ✓ | ✓ | ✓ |
| Staff roles | ✗ | ✗ | ✗ | ✓ | ✓ |
| Organisation roles | ✗ | ✗ | ✗ | Org only | ✓ |
| Master data | ✗ | ✗ | ✗ | ✗ | ✓ |
| All venues | ✗ | ✗ | ✗ | ✗ | ✓ |

## Network & Transport

### HTTPS Everywhere
- **Supabase**: HTTPS only (project URL)
- **Cloudflare Pages**: HTTPS only
- **Edge Functions**: HTTPS only
- **Storage**: HTTPS only
- **Web Push**: HTTPS endpoints only

### CORS
- Supabase handles CORS for anon key
- Edge Functions: Configured per function

## Storage Security

### Buckets
| Bucket | Access | Contents |
|---|---|---|
| `venue-photos` | Public read (verified venues) | Gym photos, cover photos |
| `gym-payment-qr` | Public read | Bank QR codes for online payment |
| `trainer-media` | Public read (verified trainers) | Trainer certificates, photos |
| `member-photos` | Private (RLS) | Member profile photos |
| `promo-videos` | Public read | Promotional videos |

### Storage Policies
- RLS-like policies via Supabase Storage policies
- Member photos: Only member + venue staff with `gym.members` can access
- Payment QR: Public (intended for members to scan)

## Vulnerability Prevention

### SQL Injection
- **All queries via Supabase client** (parameterized)
- **RPC functions** use parameterized `USING` clauses
- **No raw SQL concatenation** in app code

### XSS
- **Flutter web** compiles to JavaScript (no direct HTML injection)
- **User content** rendered as text, not HTML
- **Markdown** not used for user content

### CSRF
- **Supabase Auth** uses JWT in Authorization header
- **Edge Functions** verify JWT
- **No cookie-based auth** for API calls

### Rate Limiting
- **Ask AI**: 25/day (staff), 15/day (public), 150/day (visitors total)
- **Draft Plan**: 10/day
- **Push**: One notification per 15 min per person (deduplication)
- **Email**: 3 retries over 2 days
- **Auth**: Supabase built-in rate limits

## Compliance Considerations (Bhutan)

### Data Localization
- Supabase project in **Singapore** (closest region)
- Consider data residency requirements for Bhutan

### Personal Data
- Health data (medical issues, measurements) treated as sensitive
- Consent implied by registration at gym
- Right to deletion via `delete-account` Edge Function

### Audit Trail
- `gym_activity_log`: Every registration, edit, payment, pause, deletion
- Trigger-based (`gym_audit_log`), cannot be modified
- Includes: who, what, when, target person, details (JSON)

## Incident Response

### Error Monitoring
- Client errors → `app_errors` table → Admin → App errors
- Edge Function errors → Supabase Dashboard → Logs
- Database errors → `scripts/test_database.sh` catches in CI

### Backup Strategy
- **Supabase Pro**: 7-day daily backups (Database → Backups)
- **Manual backup**: `scripts/backup_supabase.sh` (weekly + before migrations)
- **Restore procedure**: Documented in README.md (accounts.sql → database.dump → deploy_supabase.sh → upload files)

## Security Checklist for Changes

### Adding New Table
- [ ] Enable RLS
- [ ] Create policies for each role
- [ ] Add to `tests/database/` if critical
- [ ] Document in DATABASE_SCHEMA.md

### Adding New Function
- [ ] Use SECURITY DEFINER
- [ ] Check `has_permission` or `has_venue_permission` at start
- [ ] Grant EXECUTE TO authenticated
- [ ] Add test in `tests/database/`

### Adding New Edge Function
- [ ] Validate caller permissions
- [ ] Use service role key only in function
- [ ] Set secrets in Supabase Dashboard
- [ ] Add test in `tests/functions/`

### Modifying Permissions
- [ ] Update `permissions` table (migration)
- [ ] Update `role_permissions` for default roles
- [ ] Update `GymPermissions` constants in Dart
- [ ] Test with each role

### Frontend Changes
- [ ] Gate UI with `access.can(permission)`
- [ ] Gate routes with `RouteGuard`
- [ ] Don't expose data user can't access