# Email Integration

## Overview
Health Pro uses Supabase Edge Functions for email delivery:
- **Class emails**: Booking confirmations, changes, cancellations
- **Auth codes**: Sign-up, forgot code, admin user creation
- **SMTP only**: TLS on port 465 (Supabase Edge Functions limitation)
- **Queue**: `private.email_outbox` table (out of app's reach)

## Email Types

### Class Emails (Automated)
Triggered by gym class booking lifecycle:

| Event | Trigger | Recipient | Template |
|---|---|---|---|
| Class booked | `gym_class_bookings` insert | Member who booked | Class details, gym info, map link, phone |
| Class booked (by desk) | `gym_class_bookings` insert | Booked member | Same as above |
| Class changed | `gym_classes`/`gym_class_days` update | Booked members | What changed (time, trainer, places, etc.) |
| Class cancelled (by gym) | `gym_class_bookings` update (cancelled by gym) | Booked members | Why cancelled (removed, moved, desk cancelled) |
| Member self-cancels | `gym_class_bookings` update (cancelled by member) | **No email** | N/A |

### Auth Emails (User-Initiated)
| Event | Trigger | Recipient | Template |
|---|---|---|---|
| Sign-up code | User enters email on sign-up | Email entered | 6-digit code (`supabase/templates/code.html`) |
| Forgot code | User clicks "Forgot code?" | Account email | New 6-digit code |
| Admin creates user | Admin → Users → New User | New user email | 6-digit code (starts as `123456`) |

## Architecture

### Email Queue (`private.email_outbox`)
```sql
CREATE TABLE private.email_outbox (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  to_email text NOT NULL,
  subject text NOT NULL,
  body text NOT NULL,  -- HTML
  status text DEFAULT 'pending',  -- pending, sent, failed
  attempts int DEFAULT 0,
  last_attempt timestamptz,
  created_at timestamptz DEFAULT now()
);
```

- **Private schema**: App cannot access (RLS bypassed only by service role)
- **Trigger**: `AFTER INSERT ON private.email_outbox` → `pg_net` → `send-email` Edge Function
- **Function claims**: Takes next batch, sends via SMTP, updates status

### Trigger Flow
```
Class booking/change/cancel occurs
         ↓
Database trigger inserts into private.email_outbox
         ↓
pg_net POST to send-email Edge Function (async)
         ↓
Function: claims batch → sends via SMTP → updates status
         ↓
Retries: Failed emails retried 3x over 2 days
         ↓
Cleanup: Emails > 30 days deleted
```

## SMTP Configuration

### Requirements
- **Port 465 only**: Supabase Edge Functions cannot reach 587 or 25
- **TLS**: Implicit TLS on port 465
- **Providers**: Gmail (app password), Brevo, Resend, Amazon SES, etc.
- **Volume**: Gmail ~500/day; higher volume needs dedicated provider

### Deploy-Time Secrets
```bash
SMTP_HOST=smtp.gmail.com          # or smtp.brevo.com, email-smtp.region.amazonaws.com
SMTP_USER=you@gmail.com           # or API key for providers
SMTP_PASS=your-app-password       # or SMTP password
SMTP_FROM='Health Pro <you@gmail.com>'
SITE_URL=https://myhealthpro.pages.dev  # For links in emails
```

### Deploy Command
```bash
SMTP_HOST=smtp.gmail.com SMTP_USER=you@gmail.com SMTP_PASS=your-app-password \
SMTP_FROM='Health Pro <you@gmail.com>' SITE_URL=https://myhealthpro.pages.dev \
SUPABASE_ACCESS_TOKEN=sbp_... SUPABASE_DB_PASSWORD=... \
scripts/deploy_supabase.sh
```

### Without SMTP
- Nothing is queued
- App works normally (in-app notifications still work)
- Class bookings show in-app notification only

## Email Templates

### Class Email Template
```html
<!-- Subject: "Class booked: Yoga at Health Pro Test Gym" -->
<!-- Body includes: -->
- Class name, date, time, duration
- Trainer name
- Gym name, address, phone
- Map link (Google Maps)
- "View in Health Pro" link (deep link to class booking)
- Unsubscribe/footer
```

### Auth Code Template (`supabase/templates/code.html`)
```html
<!-- Subject: "Your Health Pro code" -->
<!-- Body: Large 6-digit code, expires in 10 minutes -->
<!-- Styled with Health Pro branding -->
```

## Edge Function: send-email

### Logic
```typescript
// 1. Claim batch of pending emails (LIMIT 50)
const { data: emails } = await supabase
  .from('private.email_outbox')
  .select('*')
  .eq('status', 'pending')
  .order('created_at')
  .limit(50);

// 2. For each email:
for (const email of emails) {
  try {
    // Send via SMTP (nodemailer or similar)
    await sendViaSMTP(email.to_email, email.subject, email.body);
    
    // Mark sent
    await supabase
      .from('private.email_outbox')
      .update({ status: 'sent', last_attempt: new Date() })
      .eq('id', email.id);
  } catch (error) {
    // Increment attempts
    await supabase
      .from('private.email_outbox')
      .update({ 
        status: 'failed', 
        attempts: email.attempts + 1,
        last_attempt: new Date() 
      })
      .eq('id', email.id);
  }
}

// 3. Retry failed (attempts < 3, last_attempt > 2 days ago)
// 4. Delete old (> 30 days)
```

### Secrets (Set at Deploy)
| Secret | Value |
|---|---|
| `SMTP_HOST` | SMTP server hostname |
| `SMTP_USER` | Username/API key |
| `SMTP_PASS` | Password |
| `SMTP_FROM` | From address with name |
| `SITE_URL` | Base URL for links |

## Recipient Resolution

### Class Emails
- **Primary**: Health Pro account email (`profiles.email`)
- **Fallback**: Member email from desk (`gym_members` → `people.email`)
- **No email**: No email sent (in-app notification still works)

### Auth Emails
- **Sign-up**: Email entered by user
- **Forgot code**: Email on account
- **Admin create**: Email provided by admin

## Testing

### Local Testing
1. Deploy with SMTP secrets
2. Create test class booking (or use test gym)
3. Book as member with account email
4. Check inbox (and spam) for email
5. Verify: class details, gym info, map link, deep link

### Test Checklist
- [ ] Class booking → email received
- [ ] Desk books member → email received
- [ ] Class time changed → email to booked members
- [ ] Class cancelled by gym → email with reason
- [ ] Member self-cancels → NO email
- [ ] Sign-up → code email received
- [ ] Forgot code → new code email received
- [ ] Admin creates user → code email received (code=123456)
- [ ] Member with no account email → fallback to desk email
- [ ] Member with no email at all → no email (in-app only)
- [ ] Email template renders correctly (HTML)
- [ ] Deep link opens correct page in app
- [ ] Retry logic: fail SMTP → retries 3x over 2 days
- [ ] Cleanup: emails > 30 days deleted

## Gmail App Password Setup
1. Google Account → Security → 2-Step Verification (enable)
2. Security → App passwords → Create new
3. Name: "Health Pro SMTP"
4. Copy 16-char password → use as `SMTP_PASS`

## Production Providers (High Volume)
| Provider | SMTP Host | Port | Notes |
|---|---|---|---|
| Brevo | smtp.brevo.com | 465 | 300/day free |
| Resend | smtp.resend.com | 465 | API-based, generous free tier |
| Amazon SES | email-smtp.region.amazonaws.com | 465 | Requires verification, $0.10/1000 |
| SendGrid | smtp.sendgrid.net | 465 | API key as password |
| Mailgun | smtp.mailgun.org | 465 | Domain verification required |

## Related Documentation
- `services/CORE_PLATFORM.md` - Email module in core
- `services/GYM_MEMBERSHIP.md` - Class booking triggers emails
- `API_OVERVIEW.md` - `send-email` Edge Function
- `NOTIFICATIONS.md` - In-app + push (complementary to email)
- `DEPLOYMENT_GUIDELINES.md` - Email deployment steps