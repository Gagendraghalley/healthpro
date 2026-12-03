# Notifications Integration

## Overview
Health Pro has a unified notification system with two delivery channels:
1. **In-app notifications** - Bell icon at top of every page
2. **Push notifications** - Web Push (browsers) + FCM (native Android/iOS)

Both channels deliver the same notification events. Push is opt-in; in-app is always available.

## Notification Events

### Gym Module Events
| Event | Trigger | Recipients |
|---|---|---|
| Join request received | `gym_join_requests` insert | Front desk (or owner/managers per settings) |
| Join request approved | `gym_join_requests` update (approved) | Requesting member |
| Join request declined | `gym_join_requests` update (declined) | Requesting member |
| Payment claim submitted | `gym_payment_claims` insert | Staff with `gym.payments` |
| Payment confirmed | `gym_payment_claims` update (confirmed) | Claiming member |
| Payment rejected | `gym_payment_claims` update (rejected) | Claiming member |
| Package ending (reminder days) | Daily job `gym_daily_maintenance` | Member (if has account) |
| Package ending (last day) | Daily job `gym_daily_maintenance` | Member (if has account) |
| Package paused | `gym_membership_pauses` insert | Member (if has account) |
| Package resumed | `gym_membership_pauses` update (resumed) | Member (if has account) |
| Removed from gym | `gym_members` status → deleted | Member (if has account) |
| Class booked | `gym_class_bookings` insert | Booking member |
| Class changed | `gym_classes`/`gym_class_days` update | Booked members |
| Class cancelled (by gym) | `gym_class_bookings` update (cancelled) | Booked members |
| Trainer assigned | `trainer_links` insert | Member, new trainer |
| Trainer changed | `trainer_links` update | Member, old trainer, new trainer |
| Trainer review | `trainer_reviews` insert | Reviewed trainer |
| Birthday wish | Daily job `gym_birthday_wishes` | Member (if has app + active package) |
| Weight logging reminder | Daily job `gym_coaching_nudges` | Member (if has app + active, 30 days no log) |
| Trainer nudge (member stalled) | Daily job `gym_coaching_nudges` | Trainer (3 weeks no progress toward goal) |

### Platform Events
| Event | Trigger | Recipients |
|---|---|---|
| New trainer request | `gym_trainers` insert (pending) | Staff with `gym.trainers` |
| Trainer verified | `gym_trainers` update (verified) | Requesting trainer |
| Trainer declined | `gym_trainers` update (declined) | Requesting trainer |
| New member review (venue) | Venue review insert | Venue staff |
| Ask AI response | AI function completes | Question asker |

## In-App Notifications

### Data Model
```sql
CREATE TABLE notifications (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  person_id uuid REFERENCES people(id) ON DELETE CASCADE,
  title text NOT NULL,
  body text NOT NULL,
  data jsonb,  -- {route: "/gyms/...", type: "join_request", ...}
  read_at timestamptz,
  created_at timestamptz DEFAULT now()
);
```

### RLS Policy
```sql
CREATE POLICY "own_notifications" ON notifications
  FOR SELECT USING (
    person_id = (
      SELECT id FROM people WHERE email = (
        SELECT email FROM auth.users WHERE id = auth.uid()
      )
    )
  );
```

### UI Implementation
- **Bell icon** in top bar (every page)
- **Notifications page**: `/notifications` (under Me menu)
- **Unread badge**: Count on bell
- **Tap notification**: Navigate to `data.route` (if provided)
- **Mark read**: On open or "Mark all read" button
- **Push toggle**: Notifications page shows push status for current device

## Push Notifications

### Architecture
```
Notification inserted into `notifications` table
         ↓
PostgreSQL trigger AFTER INSERT
         ↓
pg_net POST to `send-push` Edge Function
         ↓
Function claims notification (ensures sent once)
         ↓
Gets person's devices from `push_devices`
         ↓
Sends Web Push (VAPID + RFC 8291) to web endpoints
         ↓
Sends FCM (HTTP v1) to Android/iOS devices
         ↓
Removes devices where push service returns "gone"
```

### Deduplication
- **One per 15 minutes per person**: `push_claim_notification` function
- Prevents notification storms from rapid events
- In-app notification still created for each event

### Device Registration
```sql
CREATE TABLE push_devices (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  person_id uuid REFERENCES people(id) ON DELETE CASCADE,
  fid text,                    -- Firebase Installation ID (native)
  endpoint text,               -- Web Push endpoint
  p256dh text,                 -- Web Push encryption key
  auth text,                   -- Web Push auth secret
  platform text,               -- 'web' | 'android' | 'ios'
  created_at timestamptz DEFAULT now()
);
```

### Web Push (VAPID + RFC 8291)
- **Keys**: Generated once via `deno run scripts/make_push_keys.ts`
- **VAPID**: Signs requests (identifies sender)
- **Encryption**: aes128gcm (RFC 8291) - payload encrypted for each endpoint
- **Implementation**: Pure WebCrypto (no external libraries)
- **Tested against**: RFC 8291's own example vectors

### FCM (Firebase Cloud Messaging)
- **Protocol**: HTTP v1 API
- **Auth**: Firebase service account (JSON key)
- **Target**: Firebase Installation ID (FID) from `push_devices.fid`
- **Channels**: Android `health_pro` channel (pop-up + sound)
- **iOS**: Push Notifications capability + APNs key in Firebase

### Service Worker
- **Custom**: `web/push_sw.js` (Health Pro's own)
- **Bootstrap**: `web/flutter_bootstrap.js` loads app without Flutter's SW
- **No offline cache**: Every visit gets latest app
- **Handles**: `push` event → shows notification → click opens route

## Opt-In Flow

### Prompt Timing
- **After sign-in**: Once per session (not on first app open)
- **"Not now"**: Waits 2 weeks before prompting again
- **Stored**: In localStorage (`pushPromptDismissedUntil`)

### Notifications Page
- **Shows**: Push status for current device (enabled/disabled)
- **Toggle**: Enable/disable push for this device
- **Sign-out**: Disables push for this device (removes tokens)

### iOS Specific
- **Web push**: Only in installed PWA (iOS 16.4+)
- **Notifications page**: Shows "Install app first" if not installed
- **Native**: Standard iOS push permission prompt

## Edge Function: send-push

### Trigger
```sql
CREATE TRIGGER send_push_notification
AFTER INSERT ON notifications
FOR EACH ROW EXECUTE FUNCTION notify_send_push();
```

### Function Logic (Deno)
```typescript
// 1. Claim notification (prevents duplicate sends)
const claimed = await supabase.rpc('push_claim_notification', {
  p_notification_id: notificationId
});
if (!claimed) return; // Already sent or not claimable

// 2. Get person's devices
const { data: devices } = await supabase
  .from('push_devices')
  .select('*')
  .eq('person_id', personId);

// 3. Send Web Push to web devices
for (const device of devices.filter(d => d.platform === 'web')) {
  await sendWebPush(device, notification);
}

// 4. Send FCM to native devices
for (const device of devices.filter(d => d.platform !== 'web')) {
  await sendFCM(device, notification);
}

// 5. Clean up gone devices (handled in send functions)
```

### Secrets Required
| Secret | Purpose |
|---|---|
| `VAPID_PUBLIC_KEY` | Web Push VAPID signing (public) |
| `VAPID_PRIVATE_KEY` | Web Push VAPID signing (private) |
| `FCM_SERVICE_ACCOUNT_FILE` | Firebase service account JSON |

### Deploy Command
```bash
VAPID_PUBLIC_KEY=... VAPID_PRIVATE_KEY=... \
FCM_SERVICE_ACCOUNT_FILE=~/keys/health-pro-firebase.json \
SUPABASE_ACCESS_TOKEN=sbp_... SUPABASE_DB_PASSWORD=... \
scripts/deploy_supabase.sh
```

### Client Setup
1. **Web**: `VAPID_PUBLIC_KEY` in `env.json` → passed to push registration
2. **Android**: `google-services.json` not used; Firebase config in `env.json`
3. **iOS**: `GoogleService-Info.plist` not used; Firebase config in `env.json`
4. **APNs**: Apple Push Notifications key in Firebase console (once)

## Rate Limits & Quotas

| Limit | Value |
|---|---|
| Push deduplication | 1 per 15 min per person |
| Web Push payload | 4KB (encrypted) |
| FCM message | 4KB |
| Daily job notifications | Batched per person |

## Testing

### Local Testing
1. Deploy with VAPID/FCM secrets
2. Build web with `VAPID_PUBLIC_KEY` in `env.json`
3. Sign in → allow push prompt
4. Trigger notification (e.g., create join request as another user)
5. Verify: in-app bell + push notification

### Test Checklist
- [ ] In-app notification appears in bell
- [ ] Push notification appears on web (Chrome/Edge/Firefox)
- [ ] Push notification appears on Android (FCM)
- [ ] Push notification appears on iOS (FCM + APNs)
- [ ] Tap push → opens correct route
- [ ] Sign out → push disabled for that device
- [ ] Sign in on new device → push prompt appears
- [ ] "Not now" → no prompt for 2 weeks
- [ ] Deduplication: rapid events → only 1 push per 15 min
- [ ] iOS: push only works in installed PWA

## Related Documentation
- `services/CORE_PLATFORM.md` - Push module in core
- `services/GYM_MEMBERSHIP.md` - Gym notification events
- `API_OVERVIEW.md` - `send-push` Edge Function details
- `SECURITY_GUIDELINES.md` - Push security
- `DEPLOYMENT_GUIDELINES.md` - Push deployment steps