# Database Schema - Health Pro

## Overview
PostgreSQL database on Supabase with Row Level Security (RLS) enabled on every table. All data access goes through the Supabase client (anon key) with RLS policies, or SECURITY DEFINER functions for privileged operations.

## Core Tables (Platform)

### Authentication & Profiles
| Table | Purpose | Key Columns |
|---|---|---|
| `profiles` | User profiles (extends auth.users) | `id` (PK, FK to auth.users), `email`, `full_name`, `phone`, `role` (admin/user), `avatar_url`, `theme_mode`, `phone_asked`, `created_at` |
| `people` | Every person Health Pro knows (with or without account) | `id` (PK), `qr_token` (healthpro:member:<token>), `full_name`, `phone`, `email`, `date_of_birth`, `blood_group`, `medical_issues`, `emergency_contact`, `photo_url`, `created_at` |
| `push_devices` | Push notification device tokens | `id`, `person_id`, `fid` (Firebase Installation ID), `endpoint`, `p256dh`, `auth`, `platform` (web/android/ios), `created_at` |

### Roles & Permissions
| Table | Purpose | Key Columns |
|---|---|---|
| `permissions` | Fixed permission keys (defined in migrations) | `key` (PK), `description`, `scope` (team/venue) |
| `roles` | Named permission sets | `id` (PK), `key`, `name`, `description`, `organisation_id` (nullable), `is_system`, `created_at` |
| `role_permissions` | Role ↔ Permission mapping | `role_id` (FK), `permission_key` (FK) |
| `user_roles` | Health Pro team role assignments | `user_id` (FK to profiles), `role_id` (FK) |
| `venue_staff` | Staff roles at venues | `id`, `venue_id`, `person_id`, `role_id`, `started_at`, `ended_at` |
| `organisation_roles` | Roles specific to an organisation | `id`, `organisation_id`, `role_id` |
| `organisation_role_settings` | Org customizations of platform roles | `organisation_id`, `role_id`, `is_disabled` |
| `organisation_role_permissions` | Org-specific permission overrides | `organisation_id`, `role_id`, `permission_key`, `granted` |

### Organisations & Venues
| Table | Purpose | Key Columns |
|---|---|---|
| `organisations` | Business entities running venues | `id` (PK), `name`, `service_type_id` (FK), `created_at` |
| `venues` | Individual locations (gyms, pools, etc.) | `id` (PK), `organisation_id` (FK), `name`, `place`, `phone`, `whatsapp`, `email`, `contact_person`, `lat`, `lng`, `opening_hours` (jsonb), `facilities` (text[]), `video_links` (text[]), `promo_video_url`, `photos` (text[]), `cover_photo`, `price_range_min`, `price_range_max`, `module_key` (e.g., 'gym_membership'), `verified`, `verification_note`, `created_at` |
| `venue_types` / `service_types` | Master list of service kinds | `id`, `key`, `name`, `description`, `icon`, `color`, `cover_photo`, `facilities` (text[]), `sort_order`, `show_before_any`, `is_active` |

### Master Data (Locations)
| Table | Purpose | Key Columns |
|---|---|---|
| `dzongkhags` | Top-level districts | `id`, `name`, `is_active` |
| `gewogs` | Sub-districts (and thromdes) | `id`, `dzongkhag_id`, `name`, `is_active` |
| `villages` | Villages/chiwogs | `id`, `gewog_id`, `name`, `is_active` |

### Modules & Configuration
| Table | Purpose | Key Columns |
|---|---|---|
| `app_modules` | Registered modules | `key` (PK), `name`, `is_enabled`, `sort_order` |
| `notifications` | In-app notifications | `id`, `person_id`, `title`, `body`, `data` (jsonb), `read_at`, `created_at` |
| `email_outbox` | Queued emails (private schema) | `id`, `to_email`, `subject`, `body`, `status`, `attempts`, `created_at` |
| `app_errors` | Client error reports | `id`, `person_id`, `message`, `stack`, `page`, `count`, `last_seen`, `created_at` |

## Gym Membership Module Tables

### Members & Registrations
| Table | Purpose | Key Columns |
|---|---|---|
| `gym_members` | Registered members at a gym | `id` (PK), `venue_id`, `person_id`, `member_code` (6-char), `date_of_joining`, `occupation`, `dzongkhag_id`, `gewog_id`, `village_id`, `emergency_contact`, `blood_group`, `date_of_birth`, `medical_issues`, `photo_url`, `trainer_id` (FK to gym_trainers), `status` (active/paused/ended/deleted), `created_at`, `updated_at` |
| `gym_subscriptions` | Member packages (memberships) | `id` (PK), `gym_member_id`, `plan_id`, `months`, `start_date`, `end_date`, `list_price`, `discount_amount`, `discount_reason`, `offer_id`, `payment_id` (FK), `status` (active/paused/ended), `created_at` |
| `gym_plans` | Package definitions | `id` (PK), `venue_id`, `name`, `description`, `price_per_month`, `sort_order`, `is_active` |
| `gym_offers` | Discount offers | `id` (PK), `venue_id`, `name`, `type` (percentage/amount), `value`, `is_active` |

### Check-ins & Attendance
| Table | Purpose | Key Columns |
|---|---|---|
| `gym_check_ins` | Member check-in records | `id` (PK), `gym_member_id`, `venue_id`, `checked_in_at` (timestamptz), `method` (qr/scanner/code) |
| `trainer_check_ins` | Trainer attendance | `id` (PK), `trainer_id`, `venue_id`, `date` (date), `arrived_at`, `method` (qr/manual) |

### Payments & Finance
| Table | Purpose | Key Columns |
|---|---|---|
| `payments` | All payments (desk + online) | `id` (PK), `venue_id`, `gym_member_id`, `gym_subscription_id`, `amount`, `method` (cash/card/bank/online), `journal_number`, `receipt_no`, `received_at`, `received_by` (person_id), `status` (completed/pending/claimed/rejected), `claim_id` (FK to gym_payment_claims), `created_at` |
| `gym_payment_claims` | Online payment claims by members | `id` (PK), `venue_id`, `gym_member_id`, `plan_id`, `months`, `journal_number`, `amount`, `status` (pending/confirmed/rejected), `rejection_note`, `claimed_at`, `confirmed_at`, `confirmed_by` |
| `gym_expenses` | Gym expenses | `id` (PK), `venue_id`, `category` (rent/salaries/equipment/...), `amount`, `paid_on`, `paid_to`, `payment_method`, `note`, `created_by`, `created_at` |
| `gym_membership_pauses` | Membership pauses | `id` (PK), `gym_subscription_id`, `start_date`, `end_date`, `days`, `reason`, `status` (active/resumed/cancelled), `created_at`, `resumed_at` |

### Classes & Bookings
| Table | Purpose | Key Columns |
|---|---|---|
| `gym_classes` | Weekly class timetable | `id` (PK), `venue_id`, `name`, `description`, `day_of_week`, `start_time`, `duration_minutes`, `trainer_id`, `max_places`, `members_only`, `is_active`, `created_at` |
| `gym_class_days` | One-date overrides (20261123000001) | `id`, `class_id`, `date`, `start_time`, `duration_minutes`, `trainer_id`, `max_places`, `cancelled`, `note` |
| `gym_class_bookings` | Member class bookings | `id` (PK), `class_id`, `class_day_id` (nullable for weekly), `gym_member_id`, `booked_at`, `cancelled_at`, `cancelled_by` |

### Trainers
| Table | Purpose | Key Columns |
|---|---|---|
| `gym_trainers` | Trainer verification at a gym | `id` (PK), `venue_id`, `person_id`, `name`, `bio`, `specialties` (text[]), `years_experience`, `photo_url`, `certificates` (jsonb), `status` (pending/verified/inactive), `decided_by`, `decided_at`, `note`, `created_at` |
| `trainer_slots` | Trainer weekly schedule | `id` (PK), `trainer_id`, `venue_id`, `day_of_week`, `start_time`, `end_time` |
| `trainer_links` | Member ↔ Trainer assignments | `id` (PK), `gym_member_id`, `trainer_id`, `started_at`, `ended_at`, `assigned_by` |
| `trainer_reviews` | Member reviews of trainers | `id` (PK), `trainer_id`, `gym_member_id`, `rating` (1-5), `comment`, `created_at` |

### Coaching & Nutrition
| Table | Purpose | Key Columns |
|---|---|---|
| `gym_body_measurements` | Body measurements | `id` (PK), `gym_member_id`, `recorded_by`, `date`, `weight`, `height`, `body_fat`, `chest`, `waist`, `hips`, `arm`, `thigh` |
| `gym_member_goals` | Member fitness goals | `id` (PK), `gym_member_id`, `goal_type`, `target_weight`, `target_date`, `activity_level`, `daily_calories`, `daily_protein` |
| `gym_member_plans` | Workout/diet plans | `id` (PK), `gym_member_id`, `trainer_id`, `title`, `plan_text`, `type` (workout/diet), `is_template`, `template_name`, `archived_at`, `created_at` |
| `gym_foods` | Shared food database | `id` (PK), `venue_id`, `name`, `calories`, `protein`, `carbs`, `fat`, `serving_size`, `serving_unit` |
| `gym_meal_templates` | Meal templates | `id` (PK), `venue_id`, `name`, `meals` (jsonb) |

### Inventory & Suppliers
| Table | Purpose | Key Columns |
|---|---|---|
| `gym_inventory_items` | Gym's own inventory | `id` (PK), `venue_id`, `name`, `category`, `quantity`, `low_stock_level`, `cost_each`, `created_at` |
| `gym_inventory_moves` | Stock history | `id` (PK), `item_id`, `move_type` (in/out/recount), `quantity`, `reason`, `moved_by`, `created_at` |
| `inventory_suppliers` | Connected suppliers | `id` (PK), `name`, `website`, `api_url`, `api_kind`, `is_active`, `created_at` |

### Enquiries & Join Requests
| Table | Purpose | Key Columns |
|---|---|---|
| `gym_enquiries` | Walk-in/call enquiries | `id` (PK), `venue_id`, `name`, `phone`, `email`, `source`, `interest`, `trial_days`, `follow_up_date`, `notes`, `status` (open/joined/closed), `created_at` |
| `gym_join_requests` | App join requests | `id` (PK), `venue_id`, `person_id`, `plan_id`, `months`, `note`, `status` (pending/approved/declined), `decided_by`, `decided_at`, `decline_note`, `created_at` |

### Communication & Activity
| Table | Purpose | Key Columns |
|---|---|---|
| `gym_member_messages` | WhatsApp/message log | `id` (PK), `gym_member_id`, `type` (reminder/birthday/...), `sent_at`, `sent_by` |
| `gym_activity_log` | Immutable audit log | `id` (PK), `venue_id`, `action`, `person_id`, `target_person_id`, `details` (jsonb), `created_at` |

### AI & Analytics
| Table | Purpose | Key Columns |
|---|---|---|
| `ai_questions` | Ask AI question tracking | `id` (PK), `person_id`, `venue_id`, `question`, `report_key`, `period_days`, `member_name`, `created_at` |

## Key Relationships

```
organisations (1) ──< venues (>1)
venues (1) ──< gym_members (>1)
venues (1) ──< gym_plans (>1)
venues (1) ──< gym_classes (>1)
venues (1) ──< gym_trainers (>1)
venues (1) ──< payments (>1)
venues (1) ──< gym_expenses (>1)
venues (1) ──< gym_inventory_items (>1)
venues (1) ──< inventory_suppliers (>1)

people (1) ──< gym_members (>1)  [person can be member at multiple gyms]
people (1) ──< profiles (0..1)   [person may or may not have account]
people (1) ──< push_devices (>1)

gym_members (1) ──< gym_subscriptions (>1)
gym_members (1) ──< gym_check_ins (>1)
gym_members (1) ──< gym_class_bookings (>1)
gym_members (1) ──< gym_body_measurements (>1)
gym_members (1) ──< gym_member_goals (0..1)
gym_members (1) ──< gym_member_plans (>1)
gym_members (1) ──< trainer_links (>1)
gym_members (1) ──< gym_member_messages (>1)
gym_members (1) ──< gym_membership_pauses (>1) [via subscription]

gym_subscriptions (1) ──< payments (>1)
gym_subscriptions (1) ──< gym_membership_pauses (>1)
gym_subscriptions (1) ──< gym_payment_claims (>1)

gym_plans (1) ──< gym_subscriptions (>1)
gym_plans (1) ──< gym_offers (>1)
gym_plans (1) ──< gym_class_bookings (>1) [via class]
gym_plans (1) ──< gym_payment_claims (>1)

gym_trainers (1) ──< trainer_slots (>1)
gym_trainers (1) ──< trainer_links (>1)
gym_trainers (1) ──< trainer_reviews (>1)
gym_trainers (1) ──< gym_classes (>1)
gym_trainers (1) ──< gym_check_ins (>1) [trainer_check_ins]
gym_trainers (1) ──< gym_member_plans (>1)

gym_classes (1) ──< gym_class_days (>1)
gym_classes (1) ──< gym_class_bookings (>1)
gym_class_days (1) ──< gym_class_bookings (>1)

venues (1) ──< organisation_roles (>1) [via organisation]
roles (1) ──< role_permissions (>1)
roles (1) ──< user_roles (>1)
roles (1) ──< venue_staff (>1)
roles (1) ──< organisation_roles (>1)
```

## Important Constraints & Rules

### Membership Expiry
- **Same date N months later**: Joining 8 Nov 2026 for 3 months → expires 8 Feb 2027
- Member can check in on expiry day
- `packageEnd` (Dart) and `gym_add_membership`/`gym_renew_member` (SQL) must stay in sync

### Pause Logic
- Pause moves package end date forward by pause days
- Renewal after pause also moves forward
- Resume early gives unused days back
- Take back (before pause starts) undoes it
- One pause at a time per subscription
- Check-in refuses paused members

### QR Codes
- **Person QR**: `healthpro:member:<random_token>` - works at every gym
- **Gym member QR (legacy)**: `sportshub:gym-member:<random_token>` - gym-specific
- **Account QR (legacy)**: `sportshub:member:<account_id>` - still works for migrated members
- New card = new token = old card stops working everywhere

### Receipt Numbers
- Per gym, sequential (1, 2, 3...)
- `payments.receipt_no` assigned at payment creation
- Older payments numbered oldest-first

### Class Booking Rules
- Book up to 2 weeks ahead, before class starts
- Members-only classes need active package covering that day + not paused
- Max places enforced under lock
- One-date overrides (`gym_class_days`): change/cancel single occurrence
- Cancelling class or moving day cancels future bookings, notifies members

### Trainer Attendance
- One record per gym per Bhutan day
- Repeat scan = "Already marked today"
- Trainer verified at gym = "Trainer arrived" (not member check-in)
- Trainer also member = "check in as member" option

### RLS Policy Patterns
```sql
-- Member sees own data
CREATE POLICY "member_own" ON gym_members
  FOR SELECT USING (person_id = auth.uid() OR person_id IN (SELECT id FROM people WHERE email = (SELECT email FROM auth.users WHERE id = auth.uid())));

-- Staff sees what permissions allow at their venue
CREATE POLICY "staff_venue" ON gym_members
  FOR SELECT USING (
    venue_id IN (
      SELECT venue_id FROM venue_staff
      WHERE person_id = (SELECT id FROM people WHERE email = (SELECT email FROM auth.users WHERE id = auth.uid()))
      AND has_venue_permission(venue_id, 'gym.members')
    )
  );
```

### SECURITY DEFINER Functions (Privileged Operations)
- `gym_register_member()` - creates member, subscription, payment
- `gym_renew_member()` - renews subscription, creates payment
- `gym_check_in_member()` - records check-in, validates package
- `gym_pause_member()` / `gym_resume_member()` - manages pauses
- `gym_delete_member()` - soft delete with confirmation
- `gym_add_membership()` - core membership logic
- `gym_save_settings()` / `gym_save_offer()` / `gym_save_class()`
- `has_permission(key)` / `has_venue_permission(venue_id, key)`
- `gym_daily_maintenance()` / `gym_birthday_wishes()` / `gym_coaching_nudges()`

## Migration Files (Key Ones)
| Migration | Purpose |
|---|---|
| Core auth, profiles, roles, permissions, venues | Platform foundation |
| `20261108000002_master_locations_data.sql` | Dzongkhag/gewog/village data |
| `20261115000001_people_and_join_requests.sql` | People, QR codes, join requests |
| `20261115000002_gym_payments_and_settings.sql` | Payments, claims, gym settings |
| `20261115000003_venue_profile.sql` | Venue profile, map, hours, facilities |
| `20261115000004_trainers.sql` | Trainer profiles, verification, slots |
| `20261115000005_push_notifications.sql` | Push notifications |
| `20261118000009_gym_inventory.sql` | Inventory, suppliers |
| `20261119000001_class_emails.sql` | Class email queue |
| `20261122000001_native_push.sql` | FCM for native apps |
| `20261123000001_gym_class_days.sql` | One-date class overrides |
| `20261128000002_test_services.sql` | 39 test venues |

## Test Files
Located in `tests/database/`:
- `scenario_test.sql` - Memberships end-to-end
- `access_test.sql` - Master data, roles, permissions
- `people_test.sql` - People, QR, join requests
- `payments_test.sql` - Payments, claims
- `profile_test.sql` - Venue profile
- `trainers_test.sql` - Trainers
- `inventory_test.sql` - Inventory, suppliers
- `class_emails_test.sql` - Class emails
- `push_test.sql` - Push notifications
- `ai_test.sql` - AI question limits
- `app_errors_test.sql` - App errors