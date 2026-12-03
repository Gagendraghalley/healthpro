# Payments Integration

## Overview
Health Pro supports two payment flows:
1. **Desk payments** - Cash, card, bank (staff records at front desk)
2. **Online payments** - Member initiates via bank app + journal number (JRN)

All payments recorded in `payments` table with sequential receipt numbers per gym.

## Desk Payments (Staff-Initiated)

### Flow
```
1. Front Desk → Register Member OR Member Page → Renew
2. Staff selects package, months, amount
3. Optional: Offer (%, fixed) or manual discount + reason
4. Staff selects payment method: cash, card, bank
5. If bank: Journal Number (JRN) entered
6. Save → RPC function creates:
   - gym_subscription (package + dates)
   - payment record (method, amount, JRN, receipt_no)
7. Receipt opens automatically
```

### Payment Methods
| Method | Code | JRN Required | Receipt |
|---|---|---|---|
| Cash | `cash` | No | Yes |
| Card | `card` | No | Yes |
| Bank Transfer | `bank` | Yes | Yes |
| Online (member) | `online` | Yes (JRN) | Yes |

### Receipt Numbering
- **Sequential per gym**: 1, 2, 3...
- **Assigned at payment creation**: `payments.receipt_no`
- **Legacy**: Older payments numbered oldest-first (pre-receipt_no)
- **Format**: Gym's next number (atomic increment in RPC)

### Offers & Discounts
- **Offers**: Pre-defined (`gym_offers`) - percentage or fixed amount
- **Manual discount**: Staff enters lower amount + mandatory reason
- **Receipt shows**: List price + discount amount + reason (or "no reason given")
- **Activity log**: Records discount + reason
- **Monthly report**: Lists discounts with totals, flags missing reasons
- **Online payments**: NO discounts applied

## Online Payments (Member-Initiated)

### Flow
```
1. Member: My Dashboard → My Services → Pay Online
2. Selects package + months → sees gym's bank QR code
3. Opens bank app → scans QR → pays
4. Enters Journal Number (JRN) from bank confirmation
5. Submit → gym_claim_payment RPC creates claim (pending)
6. Staff notified: "Payments to confirm" (Front desk menu, badge count)
7. Staff verifies JRN with bank statement
8. Staff action:
   - CONFIRM → gym_confirm_payment_claim
     - Creates subscription (starts on current end date or today)
     - Creates payment (method: bank, JRN stored)
     - Receipt generated
   - REJECT → gym_reject_payment_claim with note
     - Member notified with desk's note
9. Member notified either way (in-app + push)
```

### Constraints
- **One pending claim per member per gym**: Enforced in RPC
- **JRN uniqueness**: Same JRN rejected at same gym (desk or online)
- **Claim expiry**: Not auto-expired; desk must confirm/reject
- **Package start**: Like renewal - on current end date (or today if expired)

### Gym Settings for Online Payment
- **Bank QR code**: Image in `gym-payment-qr` bucket (public)
- **Payment details**: Shown with QR (account name, number, bank)
- **Configured in**: Gym Settings → Membership Settings

## Payment Data Model

### payments Table
```sql
CREATE TABLE payments (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  venue_id uuid REFERENCES venues(id),
  gym_member_id uuid REFERENCES gym_members(id),
  gym_subscription_id uuid REFERENCES gym_subscriptions(id),
  amount numeric NOT NULL,
  method text NOT NULL,  -- 'cash' | 'card' | 'bank' | 'online'
  journal_number text,   -- For bank/online
  receipt_no int NOT NULL,  -- Sequential per venue
  received_at timestamptz DEFAULT now(),
  received_by uuid REFERENCES people(id),  -- Staff who recorded
  status text DEFAULT 'completed',  -- completed, pending, claimed, rejected
  claim_id uuid REFERENCES gym_payment_claims(id),  -- For online
  created_at timestamptz DEFAULT now()
);
```

### gym_payment_claims Table
```sql
CREATE TABLE gym_payment_claims (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  venue_id uuid REFERENCES venues(id),
  gym_member_id uuid REFERENCES gym_members(id),
  plan_id uuid REFERENCES gym_plans(id),
  months int NOT NULL,
  journal_number text NOT NULL,
  amount numeric NOT NULL,
  status text DEFAULT 'pending',  -- pending, confirmed, rejected
  rejection_note text,
  claimed_at timestamptz DEFAULT now(),
  confirmed_at timestamptz,
  confirmed_by uuid REFERENCES people(id)
);
```

### Unique Constraints
```sql
-- One pending claim per member per venue
CREATE UNIQUE INDEX ON gym_payment_claims (venue_id, gym_member_id) 
WHERE status = 'pending';

-- JRN unique per venue (across payments + claims)
-- Enforced in RPC functions
```

## RPC Functions

### gym_register_member (includes payment)
```sql
-- Creates: gym_member + gym_subscription + payment
-- Parameters: venue_id, person_id, member_code, ..., plan_id, months, amount_paid, offer_id, discount_amount, discount_reason, received_by
-- Returns: {member_id, subscription_id, payment_id, member_code, qr_token}
```

### gym_renew_member (includes payment)
```sql
-- Creates: new gym_subscription + payment
-- Parameters: subscription_id, plan_id, months, amount_paid, offer_id, discount_amount, discount_reason, received_by, payment_method
-- Returns: {subscription_id, payment_id, new_end_date}
```

### gym_claim_payment (member initiates)
```sql
-- Creates: gym_payment_claims (pending)
-- Parameters: venue_id, person_id, plan_id, months, journal_number, amount
-- Returns: {claim_id, status}
-- Checks: No existing pending claim, JRN not used at venue
```

### gym_confirm_payment_claim (desk confirms)
```sql
-- Creates: gym_subscription + payment (method: bank)
-- Parameters: claim_id, confirmed_by
-- Returns: {subscription_id, payment_id, new_end_date}
-- Starts on: current subscription end date (or today if expired)
```

### gym_reject_payment_claim (desk rejects)
```sql
-- Updates claim status, notifies member
-- Parameters: claim_id, rejection_note, rejected_by
-- Returns: void
```

## Receipts

### Generation
- **Every payment** gets receipt (desk + online)
- **Receipt number**: Sequential per gym (`payments.receipt_no`)
- **PDF generation**: Client-side (Flutter) or server-side (future)

### Receipt Content
- Gym name, address, phone, email
- Member name, member code
- Package name, months, start/end dates
- List price, discount, amount paid
- Payment method, JRN (if bank/online)
- Receipt number, date
- Received by (staff name)

### Access
- **Staff** (`gym.payments` or `gym.members` or `venue.income`): All receipts
- **Member** (own payment): Last 10 receipts in My Services → Receipts
- **Actions**: Print (web), Save image/Share (mobile), WhatsApp

### WhatsApp Receipt
- `gym_payment_receipt` function generates message
- Opens WhatsApp with pre-filled receipt details
- Available to: Staff who see payments, member who paid

## Income & Expenses Reporting

### Payments & Income Screen
- **12 months** overview
- **By payment method**: Cash, card, bank, online
- **Every payment**: With receipt number, package, member
- **Export**: Excel (.xlsx)

### Expenses & Profit Screen
- **Categories**: Rent, salaries, equipment, repairs, utilities, supplies, marketing, other
- **Fields**: Date, amount, payment method, paid to, note
- **Report**: Month's income, expenses, profit/loss
- **12-month comparison**: Side by side
- **Breakdown**: What money went on
- **Export**: Excel
- **Activity log**: Every expense change logged

## Accounting Considerations

### Revenue Recognition
- **Desk payments**: Recognized at payment date
- **Online payments**: Recognized at confirmation date (desk verifies)
- **Package revenue**: Spread over package duration (not implemented - cash basis)

### Tax Compliance
- **Not implemented**: No tax calculation, no GST/VAT fields
- **Receipts**: Show amounts only
- **Export**: Raw data for external accounting

### Currency
- **Bhutanese Ngultrum (Nu.)**: Only currency
- **Supplier catalog**: Shows USD (DummyJSON test) - display only

## Edge Cases

### Failed Online Payment
- Member enters wrong JRN → desk rejects with note
- Member can submit new claim
- No automatic expiry of claims

### Duplicate JRN
- Desk records payment with JRN → later member claims same JRN → rejected
- Member claims JRN → desk later tries same JRN → rejected
- Enforced in both `gym_confirm_payment_claim` and desk payment RPC

### Refunds
- **Not implemented**: No refund flow
- **Workaround**: Delete member (keeps payment in income) + manual adjustment

### Partial Payments
- **Not supported**: Full package amount required
- **Workaround**: Offer/discount for partial

### Multi-Gym Payments
- Each gym has independent payment sequence
- Member pays separately at each gym
- Receipt numbers per gym

## Testing

### Test Scenarios
1. Register member with cash → receipt #1
2. Register member with card → receipt #2
3. Register member with bank + JRN → receipt #3
4. Renew with offer (10%) → receipt shows list price + discount
5. Renew with manual discount + reason → receipt shows reason
6. Member pays online → claim created → desk confirms → subscription starts
7. Member pays online → desk rejects with note → member notified
8. Duplicate JRN (desk then online) → rejected
9. Duplicate JRN (online then desk) → rejected
10. Two pending claims same member/gym → second rejected
11. Receipt numbering sequential per gym
12. Export payments to Excel
13. Export expenses to Excel
14. Activity log captures payment events

### Test Gym Settings
- Bank QR code uploaded to `gym-payment-qr` bucket
- Payment details entered in Membership Settings
- Test member account: `test.member@example.com` (code 123456)

## Related Documentation
- `services/GYM_MEMBERSHIP.md` - Payment flows in gym module
- `API_OVERVIEW.md` - Payment RPC functions
- `DATABASE_SCHEMA.md` - Payment tables
- `COMMON_BUSINESS_RULES.md` - Payment business rules
- `SECURITY_GUIDELINES.md` - Payment security (RLS, RPC permissions)