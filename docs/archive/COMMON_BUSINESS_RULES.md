# Common Business Rules - Health Pro

## Overview
These business rules apply across the platform and are shared between services. They define the core operational logic that must be preserved when implementing features.

## Membership & Package Rules

### Package Duration & Expiry
- **Same date N months later**: A package starting on the 8th of a month expires on the 8th N months later
- **Both ends inclusive**: Member can check in on start date AND end date
- **Example**: Joining 8 Nov 2026 for 3 months → expires 8 Feb 2027 (can check in on 8 Feb)
- **Renewal starts on expiry date**: So dates don't drift (8 Feb → 8 May → 8 Aug)
- **If already expired**: Renewal starts today
- **Months range**: 1 to 24 months per package purchase

### Package Pricing
- **List price**: Plan's price_per_month × months (calculated by `gym_package_price` function)
- **Offers**: Percentage (e.g., 10%) or fixed amount (e.g., Nu. 500)
- **Manual discount**: Desk can enter lower amount with mandatory reason
- **Receipt shows**: Full list price + discount amount + reason (or "no reason given")
- **Activity log records**: What was discounted and why
- **Online payments**: No discounts applied

### Membership Statuses
| Status | Description | Check-in Allowed |
|---|---|---|
| `active` | Current package valid, not paused | ✓ |
| `paused` | Package paused (travel/illness/injury) | ✗ |
| `ended` | Package expired, not renewed | ✗ |
| `deleted` | Member removed from gym | ✗ |

## Pause Rules
- **Duration**: 1 to 180 days
- **Start date**: Today or future date
- **Reason**: Required (travel, illness, injury, other)
- **Effect**: Package end date moves forward by pause days
- **Renewal after pause**: Also moves forward (nothing paid for is lost)
- **Resume early**: Unused pause days added back to package end
- **Take back**: Before pause starts, cancels pause entirely
- **One pause at a time**: Per subscription
- **Notifications**: Member with app notified on pause + resume
- **Visibility**: "Paused until [date]" shown on My Dashboard, My Gym, member page

## Check-In Rules
- **Valid if**: Active package at that gym covering today (end_date >= today) AND not paused
- **Methods**: QR scan (camera), USB scanner (types member code), manual 6-char code entry
- **Trainer QR**: Records "Trainer arrived" (not member check-in)
- **Trainer also member**: Offered "check in as member" option
- **Failed check-in shows**: Reason (expired, paused, not a member, online payment pending)
- **Expired today**: Still allowed (both ends inclusive)
- **Online payment pending**: Shows at check-in, desk can confirm/reject

## QR Code System

### Person QR (Universal)
- **Format**: `healthpro:member:<random_token>`
- **One per person**: Works at every gym they're registered
- **Regenerate**: "Get new QR code" → old token invalidated everywhere
- **New card at desk**: Same effect (new token)

### Legacy QR Codes (Still Work)
- **Gym member QR**: `sportshub:gym-member:<random_token>` (gym-specific)
- **Account QR**: `sportshub:member:<account_id>` (pre-migration)
- **Migration**: 20261118000015 moved account members to gym_members with new tokens

### QR at Desk
- **Any valid QR** (person, gym, account) → checks in at that gym if member
- **Not a member here**: "Add to this gym" → Register Member pre-filled with person details
- **Person details**: From `gym_person_details(person_id)` function

## Payment Rules

### Desk Payments (Cash/Card/Bank)
- **Receipt number**: Sequential per gym (1, 2, 3...)
- **Older payments**: Were numbered oldest-first (legacy)
- **Methods**: cash, card, bank, online
- **Journal number**: For bank/online payments
- **Offers applied**: At time of sale
- **Activity log**: Single entry for register+payment

### Online Payments (Member-Initiated)
1. Member taps "Pay online" on My Dashboard/My Gym
2. Chooses package + months
3. Scans gym's bank QR in their banking app
4. Pays, enters **Journal Number (JRN)**
5. **One pending payment at a time** per member per gym
6. **JRN uniqueness**: Same JRN rejected at same gym (desk or online)
7. Desk notified → "Payments to confirm" (Front desk menu)
8. Desk verifies with bank → **Confirm** (package starts like renewal) or **Reject** with note
9. Member notified either way

### Payment Confirmation
- **Confirmed**: Creates subscription + payment record (method: bank, JRN stored)
- **Start date**: Current package end date (or today if expired)
- **Rejected**: Member notified with desk's note, can try again

## Join Request Flow
1. **Member scans gym QR** → Opens gym page with `?join=1`
2. **Taps "Ask to join"** → Chooses package + months + note
3. **Request created** → `gym_join_requests` (status: pending)
4. **Notification**: Front desk (or owner/managers only per gym settings)
5. **Desk action**: **Add** (opens pre-filled Register Member → saves = approve) or **Decline** with note
6. **Member notified**: Approved (with membership details) or Declined (with note)
7. **Auto-close**: Requests pending > 30 days closed by daily job
8. **Phone match**: Registering same phone marks enquiry as joined

## Enquiry & Trial Flow
- **Walk-ins/calls**: Logged via "Enquiries & trials" (Front desk menu)
- **Fields**: Source, interest, trial days (1-30), follow-up date, notes
- **Dashboard count**: Follow-ups due today + ended trials
- **Register from enquiry**: Pre-fills name + phone; same phone → marks enquiry joined
- **Trial**: Free access for N days (handled as package with 0 price?)

## Class Booking Rules
- **Booking window**: Up to 2 weeks ahead
- **Cutoff**: Before class start time
- **Members-only classes**: Need active package covering that day + not paused
- **Open classes**: Any signed-in user can book
- **Max places**: Enforced under lock (concurrent-safe)
- **Waitlist**: Not implemented
- **Cancellation**: Member can cancel before start; desk can remove anytime
- **Class over**: Bookings stay (no "take out" after class ends)

### One-Date Overrides (20261123000001)
- **Change single occurrence**: Time, trainer, places, cancel
- **Never below booked count**: Places can't go lower than current bookings
- **Note required**: For change/cancel
- **Back to timetable**: Undoes override
- **Cancelled date**: Shows "Cancelled" on gym page + My Gym; booking refused
- **Booked members notified**: App notification + email (if email configured)
- **Weekly template unchanged**: Only that date affected

## Trainer Rules

### Verification
- **Trainer applies**: "Train at a gym" → gym staff notified
- **Staff verifies**: Checks certificates → Verify or Decline with note
- **One gym's decision**: Doesn't affect other gyms
- **Inactive**: Either gym or trainer can make inactive at that gym
- **Reactivation**: Gym can reactivate later

### Schedule
- **Weekly slots**: Days + times per gym
- **No overlap**: Across gyms (enforced in `trainer_slots`)
- **Gym sees**: Own times + "Not available" for other gyms (never other gym name)
- **Public profile**: Shows verified gyms' times

### Attendance
- **Method**: QR scan at Check-in or "Mark arrived" button
- **One per gym per Bhutan day**: Repeat = "Already marked today"
- **Trainer verified there**: Records as "Trainer arrived" (with today's times)
- **Trainer also member**: Offered "check in as member"
- **Visibility**: Gym sees own 30 days; trainer sees all gyms on own page

### Member Assignment
- **Member chooses**: My Dashboard → My Gym → Choose/Change trainer
- **Desk assigns**: Under member check-in or member page
- **Notifications**: Old trainer, new trainer, member (if desk assigned)
- **History**: `trainer_links` keeps full history with dates

### Reviews
- **Only by members who had them as trainer**
- **Stars (1-5) + comment**
- **On trainer's public profile**
- **Trainer notified**
- **No replies**

## Coaching & Nutrition Rules

### Measurements
- **Recorded by**: Gym staff (with gym.members), member's trainer, or member (own only)
- **Fields**: Weight, height, body fat, chest, waist, hips, arm, thigh
- **Shown on**: Member page, My Gym, Trainer's My Members
- **Calculations**: BMI from latest height (WHO bands), weight change from first entry

### Goals
- **Set by**: Member or trainer
- **Fields**: Goal type, target weight, target date, activity level
- **Calculated**: Daily calories, daily protein
- **Visible to**: Member, their trainer, gym staff

### Plans (Workout/Diet)
- **Created by**: Trainer or gym staff (with gym.members)
- **For**: One specific member
- **Types**: Workout (text) or Diet (meals from shared food list)
- **Templates**: Can save as gym template; start from template
- **AI Draft**: "Draft with AI" (10/day) fills form from member's numbers + goal
- **Archiving**: Old plans archived, not deleted
- **Notifications**: Member notified when plan given or changed

### Food Database
- **Shared per gym**: `gym_foods` (name, calories, protein, carbs, fat, serving)
- **Used in**: Diet plans, meal templates
- **Meal templates**: Pre-built meals for quick diet plan creation

## Reminders & Notifications

### Package Ending Reminders
- **Gym configures**: Reminder days (1, 3, 7, 14, 30 days before end; default: 3)
- **Also sent**: On package's last day (with renewal instructions)
- **Channels**: In-app notification + WhatsApp button (desk) + Push notification
- **WhatsApp tracking**: `gym_member_messages` logs each send; button shows "Reminded yesterday" for 7 days
- **Only if**: Member has account (their own or linked to registered person)

### Birthday Wishes
- **Daily job**: 08:05 Bhutan time
- **Recipients**: Members with app + active package (or ended within 90 days)
- **Channel**: Push notification + WhatsApp button on member page (on birthday)
- **Feb 29**: Sent on Feb 28 in non-leap years

### Coaching Nudges
- **Daily job**: 08:15 Bhutan time
- **Weight logging**: Members with app + active package, last measurement ≥ 30 days ago
- **Trainer alert**: Member's weight hasn't moved toward goal for 3 weeks (21 days)
- **Frequency**: Once per 30 days (member), once per 21 days (trainer)

### Class Notifications
- **Booking confirmation**: Email + notification
- **Class changes**: Email + notification to booked members
- **Cancellation by gym**: Email + notification (reason: cancelled/moved)
- **Self-cancellation**: No email/notification

### Other Notifications
- Join request approved/declined
- Payment confirmed/rejected
- Pause/resume
- Removed from gym
- Trainer assigned/changed
- New review (trainer)
- Birthday wish

## Activity Log (Audit Trail)
- **Immutable**: Nobody can change or delete (owner included)
- **Trigger-based**: `gym_audit_log` trigger on relevant tables
- **One action = one line**: Register + package + cash = one entry
- **Captures**: Who, what, when, target person, details (JSON)
- **Includes**: Register, edit, new card, sell/renew package, take payment (journal + receipt), confirm/reject online payment, pause/resume/cancel, change package price, add staff
- **Excludes**: Daily job changes
- **Filterable**: By kind, by who, by name
- **Member page**: Shows their own history

## Offers & Discounts
- **Types**: Percentage (e.g., "Student 10%") or Amount (e.g., "Couple Nu. 500")
- **Applied at**: Desk sale (Register Member, Renew)
- **Online**: No discounts
- **Receipt**: Shows full price + discount
- **Activity log**: Records discount + reason (or "no reason given")
- **Monthly report**: Lists discounts with totals, flags missing reasons

## Expenses & Profit
- **Categories**: Rent, salaries, equipment, repairs, utilities, supplies, marketing, other
- **Fields**: Date, amount, payment method, paid to, note
- **Report**: Month's income, expenses, profit/loss; last 12 months comparison; expense breakdown
- **Export**: Excel
- **Activity log**: Every expense change logged

## Inventory Rules
- **Items**: Equipment, supplements, towels, etc.
- **Stock moves ONLY through**: Stock In, Take Out (used/sold/damaged), Recount
- **History**: Every move logged with who, when, reason (`gym_inventory_moves`)
- **Low stock alert**: Dashboard shows count of items low/out
- **Suppliers**: View-only from connected systems (currently DummyJSON test)
- **Purchasing**: Done in supplier's own system ("View in <supplier>")

## Venue Profile Rules
- **Required**: Name, place, phone, WhatsApp, email, contact person, map location
- **Opening hours**: Per day (closed, or 1-2 time ranges e.g., 6-10am and 4-9pm)
- **Facilities**: Type's suggested + custom
- **Media**: Up to 10 video links (YouTube/Facebook), 1 promo video (20MB), 30 photos
- **Price range**: Calculated from active packages (lowest/highest), never typed
- **Verification**: New venues "Being verified" until admin approves
- **Profile changes**: Photos/videos/facilities/hours changes don't re-trigger verification

## Multi-Venue / Organisation Rules
- **Organisation** = business with multiple venues (branches)
- **Roles**: Health Pro-wide OR organisation-specific
- **Owner**: Always everything at all their venues
- **Organisation role management**: Requires `venue.roles` at ALL organisation's venues
- **Cross-venue**: Person can be owner at one gym, member at another

## AI Usage Rules (Ask AI)
- **Gym staff**: 25 questions/person/Bhutan day (`ask-ai`)
- **Public signed-in**: 15 questions/account/day (`ask-health-pro`)
- **Public unsigned**: 15 questions/IP hash/day, 150 total/day (`ask-health-pro`)
- **AI never sees gym data**: Only decides which report to run
- **App executes report**: Numbers always Health Pro's own, follow user's permissions
- **Privacy**: Only question text leaves Health Pro (to Cloudflare)
- **Member names in questions**: Staff may type names; public chat warns against it
- **Draft Plan**: 10 drafts/day per person (trainer/staff with gym.members)

## Date & Time Rules
- **Timezone**: Asia/Thimphu (Bhutan time) for all dates
- **Daily jobs**: 00:05, 08:05, 08:15 Bhutan time (pg_cron scheduled at UTC equivalents)
- **Package dates**: Date only (no time), both ends inclusive
- **Check-in timestamp**: Timestamptz (records exact moment)

## Service Type Master Data
- **18+ types**: Gym, Fitness Centre, Swimming Pool, Cycling, Sports Facility, Wellness Centre, Yoga & Meditation, Archery, Martial Arts, Trekking & Hiking, Climbing, Racquet Sports, Golf, Sports Academy, Running Club, Physiotherapy & Rehab, Hot Stone Bath, Nutrition & Diet
- **Each has**: Key, name, description, icon, color, cover photo, suggested facilities, sort order
- **"Show before any"**: Whether type appears on Services page before first venue verified
- **Turn off**: No new registrations; existing keep type
- **Delete**: Only if no venues use it
- **Changes**: Immediate on Services page (no app update needed)

## Location Master Data
- **Hierarchy**: Dzongkhag (20) → Gewog/Thromde (216) → Village/Chiwog (4,499)
- **Source**: BRECSA service (cleaned in migration 20261108000002)
- **Never deleted**: Turned off only (addresses keep pointing)
- **Forms**: LocationFields (dzongkhag → gewog → village cascading)

## Open Questions / Conflicts
1. **Trial implementation**: How are free trials technically implemented? (Package with 0 price? Separate trial table?)
2. **Supplier catalog**: Real supplier integration pending API availability
3. **Module expansion**: Coaching module planned but not built - how will nutrition data integrate?
4. **Offline support**: PWA has no offline cache - is this intentional for all modules?
5. **Multi-language**: Currently English/Dzongkha only in AI; UI is English only