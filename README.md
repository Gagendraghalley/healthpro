# Kuzu Help (version 1)

Flutter + Supabase app and website for booking sports grounds in Bhutan.

## About

Kuzu Help is a mobile app for Android and iPhone, and a website (kuzuhelp.com), for
**sports grounds** in Bhutan: players find futsal, football, basketball and badminton
grounds near them, see their free times and book by the hour, find a team to play, and
follow and enter tournaments; grounds run their bookings, tournaments, equipment and
billing from it. Every important step sends an in-app notification and, once set up, a
push notification to the person's phone.

**Home services** (workers and the customers who hired them) were part of it at first,
and come back in a later phase: they were taken out of the app and the database
(see *Home services, taken out* below). Git history has their code.

## First-time setup

1. Unzip this folder and open a terminal inside `bhutan_services/`.
2. The Android and iOS platform folders are already generated with the organisation ID
   `bt.kuzuhelp`: the app ID is `bt.kuzuhelp.app` on Android (the package name registered
   in the Google Play Console) and `bt.gov.kuzuhelp` on iOS. These cannot be
   changed after publishing.

3. Install packages:

   ```
   flutter pub get
   ```

4. Set up Supabase (build guide, Phases 1–2): in the SQL Editor run `supabase/schema.sql`
   once. In Authentication → Email Templates, show the code `{{ .Token }}` instead of the
   link in **both** the Magic Link and the Confirm signup templates (brand-new users get
   the Confirm signup email; 'Forgot password?' codes use Magic Link).
   In the Email provider settings, set **Minimum password length** to 8 to match the app,
   and leave **Secure password change** off (otherwise a user who confirmed their code
   more than a day ago can't set their first password).

   How login works: new users confirm their email with a 6-digit code, then must choose
   a password (A5) before anything else. After that they log in with email and password.
   'Forgot password?' sends a code and ends on A5 again. Whether a user has set a
   password is kept as `has_password` in their Supabase user metadata.
   Admins (made with the SQL line at the end of `schema.sql`) are never made to set a
   password: they can log in with just the code from 'Forgot password?', or set a
   password in Settings.

   Then run `supabase/updates.sql` in the SQL Editor (copy all of it, paste, Run). It is
   safe to run again, so run the latest version whenever the app says "The database
   needs an update". It adds:
   - **Home services, taken out** (section 0): takes the home services' tables out of
     databases that had them, with everything in them, and makes their customers and
     workers players. See *Home services, taken out* below first.
   - **Deactivating users**: admins blacklist users from Settings → Users. A deactivated
     user only sees why and can log out; the database refuses their changes and hides
     their reviews. Admins can't be deactivated.
   - **Checking emails**: log-in says when no account uses an email.
   - **Notifications**: a bell on every home screen with each user's own list, updated
     live (it adds the `notifications` table to Supabase Realtime). The database adds
     them itself, so they can't be faked from the app: admins hear someone registered
     (after entering their email code); everyone gets a welcome, and hears their account
     was deactivated or reactivated; sports grounds, tournaments and billing add their own
     (sections 13 to 20). Tapping a notification opens what it's about.
   - **Sports grounds** (section 13): players (everyone who signs up) start on the
     grounds near them and their bookings. An admin
     registers each futsal or football ground together with its **ground manager**, the one
     person who runs it (Settings → Sports grounds → Register a ground: the ground's details,
     its type and price per hour, and the manager's name, email and phone, saved together;
     the database makes all of them or none). The manager's account is made from their name
     and email (the `create-venue-manager` Edge Function, below); to log in the first time
     they tap 'Log in', then 'Forgot password?', get a code by email and choose a password.
     From then on the app opens on their ground: once, they set its **timings** ('Set
     timings'): for each day, Monday to Sunday, as many times as they like, e.g. Sunday
     6–9 pm, 8–10 pm and 10 pm–12 am (a day with none is closed). Later they change them the
     same way, and the type and price under 'Edit ground'. They answer booking requests (or
     have them confirmed automatically); add a booking for someone who calls ('Add a
     booking' on Bookings: confirmed at once, and everyone sees the time as booked); hold a
     time every week for a team that always plays then ('Regular bookings', one day or more a
     week, e.g. Tuesday and Friday, or 'Mark as regular' on a confirmed booking: the same
     days and times every week until they edit or
     remove it; everyone sees it as a regular booking, nobody else can book it); keep 'Booking records' of everyone who
     has booked, with their phone, how often and when last; block time; mark bookings
     played, no-show or paid; see the money collected ('Income', section 15 below); and
     pause bookings. Admins can do all of that for any ground, and change or remove its
     manager; a ground without an active manager, or without timings, can't be booked.
     Admins' accounts can't be ground managers.
     **Before the manager has an email**: leave the manager's email empty on Register a
     ground (their name and mobile are kept; the price can wait too). The ground is saved
     with no manager and no free month yet. With **Show to players** on (on the form, or on
     the ground's page later; it needs the ground's photo and its place on the map, besides
     its phone and dzongkhag), players see it in the app and on the website with **WhatsApp
     only**: no Book, Call, reviews or cancelling rules, "Booking on Kuzu Help opens soon".
     Off, it's hidden. Once they agree, **Add manager** on its page starts with the kept
     name and mobile: add their email, and their account is made as above. Their free month
     starts then, its ground to invite becomes Joined, and booking opens once they add its
     price and timings. Players pick a day, then one
     of its times, and book the whole time, up to one week ahead (by phone too), in Bhutan time; the price is
     its hours at the day price, or at the night price for hours from the time it starts (most grounds have one price all day). The database works out the price and refuses
     a time that is taken, or runs into a taken one, even when two people book at once.
     Requests the manager doesn't answer within 12 hours are cancelled and the time is free
     again. Each step notifies the other person, and players can review a ground once they
     have played there. Sports grounds are public: from Welcome ('Browse sports grounds')
     anyone can see grounds, prices, timings, reviews and which times are booked, on hold or
     free, without an account; 'Create a free account to book' or 'I have an account: log
     in' takes them there, then back to the ground. The phone apps' Welcome also shows,
     before anyone logs in, what the website's home page does: **Play tonight** and **Find
     a match**, the three best-rated grounds anywhere in Bhutan (not only the area's, so it
     never asks for the phone's location first), the next two tournaments, how it works and
     the questions (the steps and questions are `WebStrings`', so change them in one place).
     Everyone who signs up is a **player**
     (role `player`), whose home is the grounds and their bookings; ground managers and
     admins are players too (`profiles.roles`), so they can book other grounds. Signing up
     with an email that has an account just logs into it. Cover photos go in the public
     `venue-photos` bucket.
     **Finding grounds**: 'Search grounds by name or place' finds them anywhere in Bhutan by
     name, town or dzongkhag. Under 'Location on the map' (Edit ground, or when registering
     one) the manager or an admin sets where the ground is: 'Use my current location' while
     standing there, or a pasted Google Maps link (Share, then Copy link; short
     `maps.app.goo.gl` links are followed in the phone app, but a browser can't follow them:
     on a computer, right-click the ground in Google Maps and click its coordinates at the top
     of the menu, then paste those. A place shared by its name leads to no coordinates, so the
     app asks for a dropped pin instead). Registering from Grounds to invite, it starts where
     the research's map link says (a Google Maps link, or a Mapcarta page, looked up on
     OpenStreetMap). Admins also have **Find it on the map**: OpenStreetMap's places with the
     ground's name in its dzongkhag, to check on Google Maps and pick (no key needed; it
     finds about half of Thimphu's grounds). Players then see how far away each ground is in
     a straight line, and 'Directions' (on its card and its page) opens Google Maps, which
     shows the road and the drive time. No Google API key or billing is needed.
     **Location**: the first time the app needs it, it asks once to use the phone's location;
     after that only when someone taps 'Nearest first' or 'How far is it from me?'. 'Your
     area' then starts as the dzongkhag the phone is in (the nearest main town in
     `dzongkhags.dart`); one picked by hand stays until the app
     is closed. Outside Bhutan no distances are shown. Every dzongkhag picker narrows as you
     type: a name, another spelling (Wangdi, Chukha) or a town (Phuentsholing, Gelephu). Optional: to tell
     players about expired requests straight away, turn on pg_cron (Database → Extensions)
     and run the `cron.schedule` line at the end of section 13 once.
     Words: in the app, a venue (the place, e.g. Babesa Futsal Ground) is called a
     **ground**. In the database it is a `venues` row with one `grounds` row (its type and
     price) and that row's `ground_time_slots` (its timings).
     Don't run the older 'Migration 02' draft: section 13 replaces it.
   - **Ground subscriptions** (section 14): each ground pays Kuzu Help every month to be
     listed for players. A new ground gets its **first month free** when it's registered
     (grounds registered before this update get theirs when you run it, and their managers
     are told). After that an admin records each month's payment on the ground's
     **Subscription** page (Settings → Sports grounds → the ground → Subscription): the
     amount, how it was paid (mBoB, mPay, bank transfer, cash) and the journal number. A
     payment is always exactly **one month**, and can only be recorded in the last 7 days
     of the current period (or once it has ended), so no ground pays more than a month at
     a time. Admins can also **Give free time** of any length (a week to a year at once,
     as often as they like), **Shorten free time** the ground hasn't had yet (e.g. 6 months
     given that should have been 1: pick the new last day, from today; months paid for
     always stay), and change each ground's monthly fee. **Billing** (Settings → Billing)
     shows every ground in one place, the soonest to end first: how many are hidden or
     due in 7 days, what came in this month, filters (to pay, free, paid), a *Record a
     payment* button on each ground that's due, and *History*, every payment and free time
     of every ground. Tapping a ground opens its Subscription page. **Billing settings**
     (the gear on Billing, or the receipt icon on Sports grounds) holds the fee new grounds get and how managers pay
     Kuzu Help (e.g. an mBoB account), shown to every manager. Only admins can change any
     of it: the database refuses everyone else. Managers see their subscription on their
     home (at the top, in orange, in its last 7 days; in red once it has ended) and on its
     page, with the fee, how to pay and the billing history. When a subscription ends, the
     ground disappears from players' lists, search and its page, nobody can book it, and
     its manager can't add bookings by phone or regular bookings until the next payment
     is recorded; bookings already made stay. Notifications (in the bell, and on the phone
     once push is set up): the manager when the free month starts, free time is given or
     shortened, or a payment is recorded (a receipt, with its invoice number), 7, 3 and 1
     days before the end, and when it ends; admins when another admin records a payment
     (not the one who recorded it), 7, 3 and 1 days before a ground's end (to collect the
     payment), and when one ends. Each payment gets an invoice number (KH-2026-00001 on),
     and its invoice is **emailed to the manager** once invoice emails are set up (below);
     admins can email one again from the envelope on the payment in the ground's billing
     history. **The reminders need pg_cron**: Database → Extensions → turn on pg_cron, then
     run `updates.sql` again (it schedules them every hour). Deploy `send-push` again for
     their push wording.
   - **Billing, made easier** (section 18): a ground's manager no longer waits for an admin to
     notice their payment. In the last 7 days of their period (or once it has ended) their
     Subscription page has **I've paid**: the amount (their fee to start with, with a nudge if
     it's different), how they paid, the journal number (needed for a transfer) and, if they
     like, a photo of the receipt (the private `payment-proofs` bucket; only they and admins
     see it). It then says the payment is waiting to be checked, and they can take it back to
     fix a mistake. *How to pay* has buttons to copy the payment details and the fee into mBoB
     or mPay, and before the payment window opens the page says the day it does. Admins see
     each payment under **Billing → Payments to check** (and on the ground's Subscription page,
     and in the bell), with the photo and anything to look at twice: an amount that isn't the
     ground's fee, or a journal number already recorded (with its invoice number) or sent with
     another payment. **Approve** records the next month with those details in one tap, as
     *Record a payment* does, so the manager is told and the invoice is emailed; **Reject**
     asks why, and the manager reads it and can send it again. Billing also shows what's **to
     collect** (the fees of the grounds that can pay now), a **Remind** button on each ground
     that's due (once a day at most; the manager gets a notification), search once there are
     more than 6 grounds, and on *History* what came in over the last 6 months. *Record a
     payment* starts with how the ground paid last time. Deploy `send-push` again for these
     notifications' push wording.
   - **Income** (section 15): 'Income' on a ground's page shows its manager (and admins)
     the money collected in a **day, week, month or year**, with arrows to go back through
     earlier ones: the total collected, how many bookings paid, and what isn't paid yet.
     A week lists its days, a month its days with money, a year its months, each with a bar
     to compare them; tap one to open it. A day lists its bookings, paid or not. A booking
     counts at its price on the day it's played: as **collected** once the manager marks it
     paid, as **not paid yet** while it's confirmed or played and not marked paid; rejected
     and cancelled bookings, blocked time and regular bookings (which have no booking to
     mark paid) don't count. **Download PDF** makes the report shown into a one-page PDF
     (the ground, the dates, the totals and the table) and opens the phone's share sheet,
     to save it (Save to Files, Drive) or send it by WhatsApp or email. The database adds
     up a week, month or year (`venue_income`), so even a year loads quickly.
   - **Tournaments** (section 16): a ground's manager (and admins) runs football and futsal
     tournaments at their grounds, from start to finish. On the manager's ground, **Tournaments**
     → *New tournament*: its name, sport, banner and logo; its days and the times matches are
     played each day; its format (**groups then knockouts**, a **league**, or **knockouts**), how
     long each half, half-time, the break between matches and a team's rest are, and extra time
     in knockouts; how many teams and the squad sizes; which of their grounds it's played on;
     when registration opens and closes; the entry fee and any other fees (optional ones teams
     choose), and whether a team is only in once it has paid; its rules, terms, and card bans.
     A tournament **played every year** starts its next season from *Next season* with the same
     settings; past seasons keep their results and winners (*Seasons*). It's a **draft** until
     it's **published** (the ground's subscription must not have ended); then its page is public
     like the grounds: anyone, logged in or not, sees it from Welcome (*Football and futsal
     tournaments*) or the Tournaments card under the grounds, with its fixtures, tables,
     teams, results, stats, announcements, rules documents and winners. **Once it's over**
     (finished, cancelled, or its last day has passed) it's no longer public: only whoever runs
     it, the ground's manager, admins and the players who registered a team still see it, with
     its results and winners (`can_see_tournament`; past seasons the same).
     **Players register a team** from its page while registration is open (with a player
     account: visitors sign up or log in first), with its name, logo, captain and squad,
     accepting its terms; one entry each. The manager approves, waitlists or rejects each entry
     (*Teams and entries*; approving stops at the number of teams set), adds teams by hand, and
     records what each team pays: paid, part paid or not yet; teams can give their mBoB or mPay
     journal number. **Groups**: a random draw with seeded teams kept apart, then teams moved
     by hand. **Fixtures**: *Plan the fixtures* gives every match a ground and kick-off over the
     tournament's days and grounds, around what's booked there already, with breaks between
     matches and rest for each team; knockouts wait for the groups and matches they come from.
     The manager looks the plan over, then publishes it: the teams are told and the time is
     **blocked on the grounds** (in whole hours), so players can't book it. Each match can then
     be moved, postponed or swapped, and given its officials. **Results**: the score, extra
     time, penalties, scorers and cards; tables (points, goal difference, goals scored, then
     head to head), top scorers, cards and suspensions follow, and knockout places fill
     themselves as groups and matches finish (the manager picks a team when nothing separates
     two). **Winners and awards** (champion, runner-up, third, top scorer, best player and
     goalkeeper, fair play, and any others), then *Finish the tournament*. **Export**: fixtures,
     tables or a full report as a PDF, or everything as an Excel workbook. Teams hear about
     their entry, payments, fixtures, moved matches, results, announcements and a cancelled
     tournament in the bell and by push, and their captain by email once tournament emails are
     set up (below). Files go in the public `tournament-files` bucket. Deploy `send-push` again
     for the tournament notifications' push wording.
     Tournaments are for football and futsal only (their scoring is goals, halves, cards and
     penalties), so a ground where neither is played (basketball, badminton) offers none: no
     *Tournaments* on its manager's home or the website's sidebar, no *Hold a tournament here*
     on its page, and it isn't among the grounds to organize one at or play one on.
     **Players organize tournaments too**, at any football or futsal ground players can book: *Organize a
     tournament* on Tournaments (choose the ground), or *Hold a tournament here* on a ground's
     page. They fill in the same form, plus their mobile and a message for the ground's manager;
     saving **asks the manager for the ground** on its days, from its first kick-off to its last
     whistle. The manager hears at once (in the bell, by push, and on screen while the app is
     open), sees *Players asking for your ground* under **Tournaments**, and from the
     tournament's page calls or messages the player, then **agrees** (saying what the ground
     costs, if they like) or **declines** (saying why). Agreeing holds those days and times on
     the ground (whole hours), so nobody else can book them; it's refused while a booking or
     regular booking has some of them. The player is told, publishes it, and runs it from start
     to finish like a manager (its matches stay within the agreed times); the manager doesn't
     run it. Declined, the player changes it and asks again. Once published, its days, times and
     grounds stay as agreed; cancelling it (or deleting a draft) frees the ground and tells the
     manager. Teams see who organizes it and can call them. A player has at most 3 requests
     waiting at once. Only the two of them (and admins) see the request's messages and price.
   - **Inventory** (section 17): a ground's manager (and admins) keeps track of the ground's
     equipment from **Inventory** on the ground's home (on the phones, and the website's
     sidebar): balls, bibs, cones, goals and nets, first aid, ground care and anything else,
     by kind, with how many there are, how many are damaged, and when each is running low.
     **+ and −** change a count with one tap. Adding an item suggests what grounds usually
     have as the name is typed (filling in its kind and when it runs low) and guesses the kind
     from the name; an empty inventory offers **Start with the usual**, a starter set for the
     ground's sport (futsal or football), to untick and count. **Lending**: balls and bibs lent
     to a team, picked from those playing today (bookings and regular bookings: their team,
     phone and the end of their game), only from what's on the shelf; **Mark returned** says
     how many came back damaged or not at all, and the counts follow. Lots not back by the
     time they were due show in red, on the page and on the ground's home. **To buy** lists
     what's running low with how many to buy, back to the most the item has had (from its
     history) or else twice where it runs low; the list copies to send by WhatsApp, and *Got
     them* adds what was bought. **History**: every change, who made it and when (quick taps
     count as one). Search and filters (running low, damaged, lent out). Players never see any
     of it; only the database's functions change it, and they check who is calling.
   - **Opponents** (section 19): for a team that has the ground but no one to play. Its
     manager opens the booking (in the app or by phone) and taps **Find an opponent**, or
     uses **Opponents** on the ground's home (on the phones, and the website's sidebar) to
     pick one of the games in the week ahead (regular bookings' days too) or another time by
     hand: the team's name and a note for other teams (e.g. *Friendly, 5-a-side, we share the
     fee*). It's then public, like the grounds: everyone sees it under **Find a match** (below
     the grounds, and in the website's sidebar) and on the ground's page, with the team, the
     time, the note and how many teams have asked, never a phone number. Players tap **We'll
     play** with their team and their mobile number (visitors sign up or log in first); the
     manager sees each team with Call and WhatsApp, and **Chooses** one, or **Puts in a team
     that called**. The chosen team is told, the others are told the match is taken, and the
     booking shows *vs* the opponent. A chosen team that can't play after all takes its
     request back (*Your requests* on Find a match), or the manager taps *Opponent can't
     play*: the search is open again.
     **Players do it themselves too.** A team that booked in the app taps **Find us an
     opponent** on its booking in My bookings, then **Post my game**: it's open at once under
     Find a match (the manager is only told). When teams ask to play, the team that booked is
     told, taps **See who wants to play**, and **Chooses** one: the two teams then see each
     other's number (Call and WhatsApp, with a greeting about the match), never before. It
     can also say *Opponent can't play* (the game is open again) or stop looking. Cancelling
     or rejecting the booking stops its search. One search at a time for each game. Everyone
     hears in the bell and by push: deploy `send-push` again for the opponent notifications'
     push wording.
   - **Game reminders** (section 20): about **2 hours before** each game, a notification (in
     the bell, and by push) with when and where: to the player who booked (confirmed
     bookings, with the opponent once one is found), to a team chosen to play under Find a
     match, and to the player who registered each tournament team, before its match. A
     ground's manager is also reminded of a booking request still unanswered, about 2 hours
     before it's cancelled for that. Each goes once; a game arranged less than 3 hours ahead
     gets none. Tapping one opens My bookings, Your requests, the match, or the ground's
     bookings. **They need pg_cron**: Database → Extensions → turn on pg_cron, then run
     `updates.sql` again (it checks every 15 minutes). Deploy `send-push` again for their
     push wording.
   - **Play tonight** (section 21): for someone who wants to play now. **Play tonight**, at
     the top of the grounds (on the phones, and the website's sidebar), lists every time still
     free **today**, or **tomorrow**, at the grounds in *Your area*, by ground: the times that
     haven't started, less those booked, waiting for an answer, or held by a regular booking,
     each with its price; nearest ground first once the phone's place is known, and by sport
     when there's more than one. Tapping a time opens the booking form with it chosen (if
     someone booked it meanwhile, the form says so). Visitors who haven't logged in see it
     too, and log in to book. The database works it all out in one call
     (`free_ground_times`).
   - **After booking, and from the manager's home** (section 13, `book_ground`): once a
     player books, the form gives way to what happened and what to do next: tell their team
     on WhatsApp (with the ground's page, so the team can book too), post the game for an
     opponent, or open My bookings. The phone they book with is kept on their profile when it
     has none, and the form fills in that phone and the team they last booked for. A
     manager's home shows the requests waiting for an answer, soonest first, with Confirm and
     Reject right there, and the Bookings card says who's playing now or next today. Run
     `updates.sql` again for the phone to be kept.

   **Deleting a ground** (section 25): an admin deletes one added to try things out, or by
   mistake, with *Delete this ground* at the bottom of its page, typing its name to confirm.
   Everything that's its goes with it: its bookings and regular bookings, tournaments,
   inventory, games needing an opponent, contacts, and subscription and billing history. Its
   manager keeps their account, and a ground to invite that became it is Interested again. A
   real ground that stops is paused instead (*Taking bookings* off), keeping its history. Run
   the latest `updates.sql` for it.

   **Ground managers' accounts** (Register a venue, and Change manager on a venue): deploy `supabase/functions/create-venue-manager/` the same way as `delete-account`
   below, named `create-venue-manager`. Only admins can call it. It makes the account
   (already confirmed), or finds the one that uses the email, and the app then gives it
   the venue. **Edit manager** puts right the manager's name and mobile number (not their
   email, which is their login): run section 27 of `updates.sql` for it.

   **Grounds sent by the people who run them** (section 22): as well as admins registering
   grounds, anyone who runs one taps **Register your ground** on the app's Welcome or the
   website's 'For venue owners', with **no account**, and sends everything an admin fills
   in on Register a ground, with 1 to 5 photos of the ground (the first becomes its
   cover), its place on the map, and their name, email and phone. Admins are notified and
   answer it from Settings → Sports grounds → **Ground applications**:
   - **Approve and list it**: their account is made (already confirmed, with a temporary
     password), the ground registered with them as its manager (its free month starts),
     and their login **emailed** to them. They log in with it, choose their own password,
     and run the ground. An email that has an account already keeps it (they log in as
     before). The admin also sees the login, to pass on if the email didn't go.
   - **Send back** with a note, which is emailed to them; they can send it again.

   One application waits at a time for each email, and at most 20 an hour are taken from
   everyone together. To set it up:
   1. Run the latest `updates.sql` (it makes the private `venue-applications` bucket too).
   2. Deploy `supabase/functions/review-venue-application/` as for `create-venue-manager`,
      named `review-venue-application`, and turn **off** *Enforce JWT verification* in its
      settings (CLI: `--no-verify-jwt`). Admins answer from the website too, and a browser
      first asks whether it may call without sending the login, which that setting refuses
      (the app then shows "Failed to fetch"). The function checks the admin's login itself.
   3. Emails use the SMTP secrets of **Invoice emails** (below): with those set, nothing more
      is needed. Optionally add the secret `APP_URL` (your website's address), which the
      emails name as where to log in. Without SMTP, grounds are still approved and sent
      back; only the emails don't go, and the admin passes the login on themselves.
   4. Deploy `send-push` again, so the new notification's push wording is right.

   **Deleting accounts** (Settings → Delete account; Apple and Google require it for apps
   with sign-up): deploy the Edge Function in `supabase/functions/delete-account/`. In
   Supabase go to Edge Functions → Deploy a new function → Via Editor, name it
   `delete-account`, paste in `index.ts`, press Deploy, and turn **off** *Enforce JWT
   verification* in its settings (or, with the Supabase CLI,
   `supabase functions deploy delete-account --no-verify-jwt`). The website calls it from
   the browser, which first asks without the login, and that setting refuses it (the
   website then shows "Something went wrong"); the function checks the login itself.
   Deploy it again whenever `index.ts`
   changes (so does `send-push`, for the booking notifications). It deletes the user's
   photos and documents in every bucket, then their account and everything linked to
   it; a ground manager's venues stay, without a manager. Admins and deactivated users can't
   delete their account (deactivated users could otherwise sign up again). Admins also
   delete other users' accounts with it, from Settings → Users (never another admin's); a
   version deployed before that only lets users delete themselves, so deploy it again.

5. Copy `config/dev.example.json` to `config/dev.json` and fill in your Supabase
   Project URL and anon (publishable) key. `dev.json` is gitignored.
   NEVER put the service_role / secret key here.

6. Run on your phone:

   ```
   flutter run --dart-define-from-file=config/dev.json
   ```

## Home services, taken out

Kuzu Help is sports grounds only for now; home services (workers, customers, job requests,
workers' reviews and reports) come back in a later phase. Their screens and code are out of
the app (git history has them), and `supabase/updates.sql` section 0 takes them out of the
database. On a database that had them, once:

1. **Back up first** (Backups, below): taking them out deletes workers' profiles, services,
   documents' records, reviews, reports, job requests and saved workers for good.
2. Run the latest `supabase/updates.sql`. Customers and workers become players; admins and
   ground managers keep their roles. Notices about home services go from everyone's bell.
3. Supabase → **Storage**: empty and delete the buckets `verification-docs` (workers' CID
   photos: private data, so don't leave it there), `work-photos` and `job-photos`. The
   database can't delete storage, so this is by hand.
4. Deploy the Edge Functions again: `delete-account`, `send-push`, `create-venue-manager`
   and `review-venue-application`.
5. Release the apps and the website.

To bring them back later, start from commit `0a7c0b4` (*fixed map issues*), the last one with them.

## Push notifications (optional; Android and iPhone)

Every notification in the bell can also reach the phone when the app is closed. Until
this is set up, the app works exactly as before (the bell only). Each piece checks its own
setup, so you can do the steps in any order; pushes start once all are done.

1. **Firebase** (free): create a project at console.firebase.google.com, then *Add app →
   Android* with the package name `bt.kuzuhelp.app`. Download its
   `google-services.json` (you only read values from it; don't add it to the project or
   to git) and copy four values into `config/dev.json`:

   | config/dev.json | google-services.json |
   | --- | --- |
   | `FIREBASE_PROJECT_ID` | `project_info.project_id` |
   | `FIREBASE_MESSAGING_SENDER_ID` | `project_info.project_number` |
   | `FIREBASE_ANDROID_APP_ID` | `client[0].client_info.mobilesdk_app_id` |
   | `FIREBASE_ANDROID_API_KEY` | `client[0].api_key[0].current_key` |

2. **A key for sending**: Firebase → Project settings → Service accounts → *Generate new
   private key*. Keep the JSON file private: it lets anyone send pushes to your users.

3. **The send-push Edge Function**: Supabase → Edge Functions → Deploy a new function →
   Via Editor, name it `send-push`, paste in `supabase/functions/send-push/index.ts`,
   Deploy. Open its settings and turn **off** *Enforce JWT verification* (the database
   proves who it is with a secret instead). Then Edge Functions → Secrets, add:
   - `FIREBASE_SERVICE_ACCOUNT`: the whole JSON file from step 2;
   - `PUSH_SECRET`: a long random text you make up (e.g. from a password generator).

4. **Tell the database where to send**: in the SQL Editor, run once (your project URL, and
   the same random text as `PUSH_SECRET`):

   ```sql
   select vault.create_secret('https://YOUR-PROJECT-ID.supabase.co', 'kuzu_project_url');
   select vault.create_secret('THE-SAME-RANDOM-TEXT', 'kuzu_push_secret');
   ```

5. Run the latest `supabase/updates.sql` (section 12 adds the phones' tokens and the sender).

6. Run the app on an Android phone, or an emulator with Google Play, log in and allow
   notifications. From then on each new notification also arrives on the phone; tapping it
   opens the same screen as tapping it in the bell. Logging out stops that phone getting
   them.

Notes:
- The push text is worded in `send-push/index.ts`, a copy of `AppStrings.notificationTitle`
  and `notificationBody`: change both together.
- Pushes show while the app is open too: iPhones show them themselves
  (`PushRepository.register`), Android through `flutter_local_notifications`
  (`PushRepository._showWhileOpen`).
- iPhones show the bell's number on the app icon: each push sets it (the unread among the
  newest 50, counted in `send-push` like `NotificationRepository._shown`), and the app
  updates it as notifications are read.
- If pushes don't arrive, look at Edge Functions → send-push → Logs, and in the SQL Editor
  `select * from net._http_response order by created desc limit 10;` for the database's calls.

### iPhones

The iOS project already has push set up (`ios/Runner/Runner.entitlements`, and
*remote-notification* in `Info.plist`); the minimum iOS is 15 because of the Firebase SDK.
It needs a paid Apple Developer team (this project uses team `6E2JNTTC36`), and:

1. **An APNs key** (developer.apple.com → Certificates, Identifiers & Profiles → Keys, with
   *Apple Push Notifications service* ticked). A team can only have two, and one key serves
   every app on the team, so an existing one can be reused: you need its `.p8` file (it can
   only be downloaded once, by whoever created it) and its Key ID. A **Sandbox** key only
   works for builds run from Xcode / `flutter run`; TestFlight and App Store builds need
   one that includes **Production**. Keep the `.p8` private: it can send notifications to
   every app on the team. It goes only into Firebase, never into the app or git.
2. **Firebase**: *Add app → iOS* with the bundle ID `bt.gov.kuzuhelp`. From its
   `GoogleService-Info.plist` (again, only read it) copy `GOOGLE_APP_ID` into
   `FIREBASE_IOS_APP_ID` and `API_KEY` into `FIREBASE_IOS_API_KEY` in `config/dev.json`.
   Then Project settings → Cloud Messaging → Apple app configuration → *APNs Authentication
   Key*: upload the `.p8` with its Key ID and the Team ID.
3. Steps 2–5 above (the service account, send-push, Vault, `updates.sql`) are shared with
   Android: do them once.
4. Test on a real iPhone, run from Xcode or `flutter run` with the team selected under
   Runner → Signing & Capabilities. (Recent simulators on Apple silicon Macs can receive
   pushes too, but a real phone is the dependable test.)

## Invoice emails (optional)

When an admin records a ground's payment, the database asks the `send-invoice` Edge
Function to email the invoice to the ground's manager (the email on their account), from
**your own mailbox** (e.g. your Gmail) over SMTP. Managers see it from *Kuzu Help* at
your address, and their replies come to you. Until this is set up, payments are recorded
and everyone is notified as before; the invoice just isn't emailed (its number still shows
in the billing history, and an admin can email it later from the envelope, which also
says what's still missing).

1. **Push's steps 3–4 first** (above): `send-invoice` uses the same `PUSH_SECRET` and the
   same two Vault secrets, so if push is set up, there's nothing more to do there. (Only
   these steps are needed for invoices, not Firebase.)
2. **A Gmail App Password**: Google Account → Security → turn on *2-Step Verification*,
   then myaccount.google.com/apppasswords → name it *Kuzu Help* → copy the 16 letters.
   This lets the function send as you without your real password; delete it there to
   stop it. (Gmail sends up to about 500 emails a day. Another provider works too: give
   its SMTP server and port 465 below.)
3. **The send-invoice Edge Function**: Supabase → Edge Functions → Deploy a new function
   → Via Editor, name it `send-invoice`, paste in `supabase/functions/send-invoice/index.ts`,
   Deploy, and turn **off** *Enforce JWT verification* in its settings, as for send-push.
   Edge Functions → Secrets, add:
   - `SMTP_USER`: your Gmail address;
   - `SMTP_PASS`: the App Password from step 2;
   - optional `INVOICE_BCC`: your own email, for a copy of every invoice;
   - optional `INVOICE_FROM`, `INVOICE_REPLY_TO`, `SMTP_HOST`, `SMTP_PORT`: see the top
     of `send-invoice/index.ts` (Gmail needs none of them).
4. Run the latest `supabase/updates.sql` (section 14 numbers the invoices and sends them).
5. Record a payment, or tap the envelope on one: the manager gets the invoice, and the
   payment in the billing history says *emailed* (pull down to refresh). If it doesn't,
   look at Edge Functions → send-invoice → Logs (`535`: the App Password is wrong).

The envelope asks before sending, and the database won't email the same invoice again
within 10 minutes, however often it's tapped. Never give an admin account to Google Play's
pre-launch report or to App Review: their testers tap every button, including Deactivate
and the envelope.

## Tournament emails (optional)

Teams' captains get an email when their entry is approved, waitlisted or rejected, when a
payment is recorded, when the fixtures are out, when their match moves, for announcements, and
if the tournament is cancelled, from the same mailbox as invoices. Until this is set up, teams
still hear in the app.

1. **Invoice emails first** (above): the same SMTP secrets, `PUSH_SECRET` and Vault secrets.
2. **The send-tournament-email Edge Function**: Supabase → Edge Functions → Deploy a new
   function → Via Editor, name it `send-tournament-email`, paste in
   `supabase/functions/send-tournament-email/index.ts`, Deploy, and turn **off** *Enforce JWT
   verification* in its settings, as for send-invoice. No new secrets.
3. Run the latest `supabase/updates.sql` (section 16). If emails don't arrive, look at Edge
   Functions → send-tournament-email → Logs.

## Finding grounds to invite (optional)

Players only come if the grounds are there, so the team calls grounds that aren't on Kuzu
Help yet and invites them to **Register your ground**. `scripts/ground_leads.ts` builds that
call list: Claude Sonnet searches the web (Google Maps listings, Facebook pages, news) for a
dzongkhag's grounds, one sport at a time, and lists each with its area, the phone it gives
for bookings, its links and the pages it was found on. You check the list, then import it
into the `ground_leads` table (`updates.sql`, section 23). Only admins see it: players never
do, because what the web says can be old or wrong, and these grounds haven't agreed to be
listed.

1. Install [Deno](https://deno.com) (`brew install deno`), and get an API key at
   [platform.claude.com](https://platform.claude.com) → API keys. One dzongkhag takes about
   10 minutes and a few dollars (the script prints what it used).
2. Research, from the project folder:
   ```
   ANTHROPIC_API_KEY=sk-ant-... deno run -A scripts/ground_leads.ts research --dzongkhag Thimphu
   ```
   This writes `grounds-thimphu.json` (gitignored: it holds phone numbers). Spell the
   dzongkhag as the app does.
3. **Check the file.** Take out what's wrong, put right what you know better. `confidence`
   says how sure the research is: `low` means an old page or a passing mention.
4. Run the latest `updates.sql`, then import, with the **service_role** key (Project
   Settings → API; never put it in the app):
   ```
   SUPABASE_URL=https://xxxx.supabase.co SUPABASE_SERVICE_ROLE_KEY=... \
     deno run -A scripts/ground_leads.ts import grounds-thimphu.json
   ```
   Grounds already in the table are left as they are, so importing again only adds new
   ones. Grounds already on Kuzu Help come in as `joined`.
5. Work through them in the app: Settings → Sports grounds → **Grounds to invite**. It
   shows the private grounds not called yet, the surest first (the chips show the others,
   and once there's more than one dzongkhag, one dzongkhag's at a time).
   Open one to call it or WhatsApp it (the invitation is typed in for you), tap where you
   are with it (Called, Interested, Joined, Said no, Wrong or closed), keep notes from the
   calls, and fix what the research got wrong with the pencil (Correct details).
   Grounds the research missed are added by hand: **Add a ground** at the bottom of the
   list, with its name and dzongkhag (any one, open or not) and whatever else you know. It
   starts as To call (needs section 26 of `updates.sql`).
6. When one wants to join, **Register this ground** on its page opens Register a ground
   with what the research found (name, place, phone, sport, price, indoor or not) filled in:
   check it with the owner, add the manager's name, email and mobile number, and register it. The ground
   to invite is then marked Joined, with *Manage this ground* to open the ground it became.

## Contacts and bookings: who got in touch through Kuzu Help

Every tap on **Call** or **WhatsApp** on a ground's page is kept, with who
tapped it and where they were, roughly: a dzongkhag and town. That's the dzongkhag the phone
is in when the app already has its location (it never asks for it for this), otherwise their
profile's area, otherwise the dzongkhag they're browsing. Never an exact position. Visitors who
aren't logged in count too, without a name; a random ID kept on their phone or browser makes
the same tap again within the hour count once, as it does for everyone. Taps by admins and by
the ground's own manager aren't kept. A ground's WhatsApp opens with "Kuzuzangpo! I found
<ground> on Kuzu Help and would like to ask about booking a time." (a booking's, on My bookings,
says it's about their booking on Kuzu Help).

- **Admins**: Settings → **Contacts and bookings** lists each tap and each ground booked in
  the app, newest first, with the person's name, phone and area, and whether they tapped on
  the website or in the Android or iPhone app. On top: the **website's visits** (how many,
  from how many browsers, how many WhatsApp messages to grounds were sent from the website,
  and the websites most visitors came from, such as facebook.com), then how many calls,
  WhatsApp messages and bookings, from how many people. Pick the last 7, 30 or 90 days or all
  time.
- **Ground managers**: **Through Kuzu Help** on their ground's home shows how many called,
  messaged or booked this month and last, and from which dzongkhags, never who. Tapping Call
  isn't agreeing to give the ground your number.

**Website visits** (section 29): the website records a visit as it opens: the random ID its
browser keeps (never who it is, nor their account), the page opened and the website they
came from (its name only). The same browser again within 30 minutes counts once, and admins'
visits aren't counted. Only admins see them, as counts (`site_visit_summary`).

To set it up, run the latest `supabase/updates.sql` (sections 24 and 29), then release the
apps and the website. Taps from before it say neither website nor app. When an account is deleted, its taps stay as anonymous counts. The privacy policy
(`privacy.html`) says all this; update the stores' privacy answers to match (below).

## Showing up on Google

The website is a Flutter app. It draws on a canvas, and its pages come after a `#`
(`/#/grounds/venue/…`), which Google doesn't index, so on its own Google finds next to
nothing to show.

So `kuzuhelp.com` itself is two pages in one (`web/index.html`). With nothing after the
address, it's a plain **home page** that Google can read and that shows at once: the
headline, the grounds (each linking to its page, below), why to use it, how it works,
tournaments, the phone apps, for venue owners, questions, and the footer with the Facebook
Page. Its words are the app's landing page's (`lib/web/web_strings.dart`,
`WebWelcomePage`), so change both together. Its buttons (**Find grounds**, **Log in**,
**Register your ground**) go to the app's pages (`/#/grounds`, …), and the app starts in
the same tab, with its loader; Back returns to the home page. The app starts straight away,
with no home page, for any address with a `#` (QR posters, shared links, the grounds pages'
buttons: these addresses never change), coming back from signing in (`?code=`), for anyone
signed in on that browser (Supabase's session in its storage), opened from a phone's home
screen, and on `localhost` while you work on it.

After each build, `scripts/build_seo_pages.mjs` fills in the home page's grounds,
tournaments and who runs the website (where `web/index.html` has `kh:` comments) and writes plain pages that
Google can read: `/grounds/`, one for each dzongkhag (`/grounds/thimphu/`, "Futsal,
football and badminton grounds in Thimphu") and one for each ground players can book, with
its sports, prices, rating and a **See free times and book** button into the app. Then
`/tournaments/` and one page for each tournament coming up or being played
(`/tournaments/druk-cup-2026/`): where and when, whether teams can register (with a
**Register a team** button) and the teams. Never players' names or the organiser's phone.
Each tournament's page tells Google it's a sports event, so it can show in Google's event
listings. Grounds' and dzongkhags' pages list their tournaments too. Once a tournament is
over (finished, cancelled, or its last day has passed) it isn't public any more, so its page
goes. It also writes `sitemap.xml` and `robots.txt`. A new ground or tournament gets its
page on the next deploy, and the nightly one (step 3) keeps each tournament's state
(registering, being played) up to date and takes down those that are over. A page that's
gone answers with `web/404.html` and the status 404, so Google drops it from its results.

People who open one from Google see the same page Google read, and its button takes them
into the app. They aren't sent on to the app by themselves: Google's spam rules count
sending visitors somewhere other than the page it read as a "sneaky redirect", and the app
takes a while to load on mobile data, so people would go back to Google. A visit that goes
on to the app still counts as from google.com (the page passes it on). `/grounds/` names
only the sports there are grounds for ("Book futsal grounds in Bhutan"), as do the
dzongkhags' pages, and every page links to the
[Facebook Page](https://www.facebook.com/p/Kuzu-Help-61595839058609/), which the home
page tells Google is the website's own.

1. The website's address is **https://kuzuhelp.com** (bought through Cloudflare, in the
   same account as the website, the `kuzuhelp` Pages project). It's attached in Compute →
   Workers & Pages → `kuzuhelp` → **Custom domains** (`kuzuhelp.com` and `www.kuzuhelp.com`);
   the old `kuzuhelp.pages.dev` stays, redirected to it (Rules → Bulk Redirects).
   The home page names `SITE_URL` as its address (a canonical link, added by
   `scripts/build_web.sh`), so Google counts `www.kuzuhelp.com` as the same page.
   `scripts/build_web.sh` builds with it as `SITE_URL`; a `SITE_URL` variable in the
   project's settings replaces it, for another address. Keep auto-renew on in Cloudflare →
   Domains → Registrations.
2. In [Google Search Console](https://search.google.com/search-console), add the website,
   prove it's yours (Cloudflare can add the DNS record for you), and under Sitemaps submit
   `sitemap.xml`. Pages usually show in Google within days to a few weeks.
3. New grounds get their pages when the website is built again: on every push, and every
   night at 02:30 (Bhutan) by `.github/workflows/rebuild-site.yml`, which calls the Pages
   project's deploy hook. To set it up once: Workers & Pages → `kuzuhelp` → Settings →
   Builds → **Deploy hooks** → *Add deploy hook* (name `nightly`, branch `main`) and copy
   its URL; then GitHub → the repository → Settings → Secrets and variables → Actions →
   *New repository secret*, named `CLOUDFLARE_DEPLOY_HOOK`, with that URL. Try it from
   GitHub → Actions → *Rebuild website* → *Run workflow*. Keep the URL private: anyone
   with it can start builds.
4. Put the same address in `config/dev.json` as `"SITE_URL": "https://kuzuhelp.com"` (see
   `config/dev.example.json`) before building the phone apps.

The same address powers **sharing**. A ground's page (*Share this ground*), a tournament's
(the share button at the top), every open match and a player's own posted game (*Share my
game*) can be sent on WhatsApp to any chat or group, copied to paste anywhere, or, on the
phones, sent to any app. Each message carries a link to that page on the website, which
opens in any phone's browser. A ground's manager also gets *Share my ground* and **Poster
with a QR code**: an A4 PDF to print and put up at the ground, whose QR code opens the
ground's page to see free times and book. The poster only appears once `SITE_URL` is set,
because a printed code can't be changed: use the address you'll keep. Without `SITE_URL`,
the website links to the address it's open at, and the phones' messages say where to get
the app instead.

On a computer, a ground's page on the website has **Book on your phone** under its booking
panel (*Open on your phone* while it can't be booked), and so does its booking screen, under
Book: a QR code of that page, to scan with a phone's camera and book, call or message it in
the phone's browser. Only on the website in a wide window, and only when tapped.

## Features guide

The website's landing page links to `web/kuzu-help-features.pdf` (under *For venue owners*,
and *Features guide* in the footer), and so does the WhatsApp invitation from *Grounds to
invite*: every feature for players, ground managers and the Kuzu Help team, with screens of
sample grounds. `web/_headers` makes it a download rather than a page. It's printed from `Kuzu Help Features.html` in the
`screenshots and documents/Features document` folder beside this project (not in the
repository). To update it, change that page, print it again with Chrome (the command is at its
top), copy the PDF over `web/kuzu-help-features.pdf`, and deploy.

## Backups (optional)

Supabase's free plan keeps no backups. Every Sunday at 02:17 (Bhutan time) a GitHub Action,
`.github/workflows/backup.yml`, copies the whole database (logins, profiles, bookings,
tournaments, everything) to a private Cloudflare R2 bucket, `kuzu-help-backups`, as one
archive, `db/kuzu-help-db-<date>.tar.gz`. The Action checks the archive opens and, once it's
in R2, that the stored copy matches it exactly; archives are kept for 60 days (about 8). With the Storage keys in step 4 it also copies
the Storage files (photos, tournament files) to `storage/`, adding new ones and never
deleting any. Users' data never goes to GitHub itself, and the Action's log names no user.

1. **The R2 bucket**: Cloudflare → R2 Object Storage. Cloudflare asks for a card or PayPal
   before it turns R2 on; the first 10 GB are free, and a few days of this app's backups are
   far less. Create bucket → name it `kuzu-help-backups` → Create. Leave it private.
2. **An R2 key**: R2 Object Storage → Manage API tokens → Create Account API token. Name it
   *Kuzu Help backups*, permission **Object Read & Write**, *Apply to specific buckets only*:
   `kuzu-help-backups`. Create, and copy the *Access Key ID* and *Secret Access Key* (the
   secret is shown only once).
3. **The database's address**: Supabase → the project → **Connect** (top of the page) →
   Connection string → Method: **Session pooler** (GitHub's computers can't reach the direct
   connection). Copy it and put the database password where it says `[YOUR-PASSWORD]`.
   Forgotten it, or it has symbols such as `@ # / ?` in it (they break the address)? Project
   Settings → Database → Reset database password, with letters and digits only. The app and
   the Edge Functions don't use it.
4. **Storage keys (optional, for the photos and files)**: Supabase → Storage → Settings →
   S3 Connection: turn on the S3 protocol if it's off, note the **Region**, then *New access
   key* and copy its *Access key ID* and *Secret access key*. They can read and change every
   file in Storage, so they go only into GitHub's secrets.
5. **GitHub secrets**: the repo on GitHub → Settings → Secrets and variables → Actions →
   *New repository secret*, one for each:

   | Secret | Value |
   | --- | --- |
   | `SUPABASE_DB_URL` | the address from step 3, password included |
   | `R2_ACCOUNT_ID` | the Cloudflare account ID: Workers & Pages → *Account details* (also the part after `dash.cloudflare.com/` in the address bar) |
   | `R2_ACCESS_KEY_ID`, `R2_SECRET_ACCESS_KEY` | from step 2 |
   | `SUPABASE_S3_REGION`, `SUPABASE_S3_ACCESS_KEY_ID`, `SUPABASE_S3_SECRET_ACCESS_KEY` | from step 4 (leave them out to back up the database only) |
6. **Try it**: GitHub → Actions → **Backup** → *Run workflow*. In a few minutes it turns
   green and R2 → `kuzu-help-backups` → `db/` has `kuzu-help-db-<today>.tar.gz`. If it's red, the step that failed
   says why (a missing secret is named).

GitHub emails you when a backup fails.

### Restoring

Do it once into a spare free Supabase project to be sure it works, before you need it.
Supabase's own guide: supabase.com/docs/guides/platform/migrating-within-supabase/backup-restore.

1. R2 → `kuzu-help-backups` → `db/`: download a `kuzu-help-db-<date>.tar.gz`, then
   `tar -xzf kuzu-help-db-<date>.tar.gz` gives its three files.
2. In the project to restore into: Connect → Session pooler address, as in step 3 above.
3. With `psql` (Postgres 15 or newer):
   ```bash
   psql --single-transaction --variable ON_ERROR_STOP=1 \
     --file roles.sql --file schema.sql \
     --command 'SET session_replication_role = replica' \
     --file data.sql --dbname "<the address from step 2>"
   ```
4. The Storage files: copy `storage/` back into the project's buckets, e.g. with rclone
   (`rclone copy r2:kuzu-help-backups/storage supabase:`, set up as in `backup.yml` with the
   project's own S3 keys).
5. If it's a **new** project: deploy the Edge Functions and their secrets again, create the
   two Vault secrets again with the new address (Push notifications, step 4), turn on pg_cron
   and run `supabase/updates.sql` again (it schedules the hourly reminders), and put the new
   Project URL and anon key in `config/dev.json` and the website's build variables in
   Cloudflare. The phone apps have the address built in, so they need a new release too.

## Sign in with Google (optional; Android and iPhone)

Adds **Continue with Google** to the log in and sign-up screen: no code to type and no
password to choose. Until it is set up the button is hidden and email sign-in works as
before. The app uses Google's own account picker and hands Supabase the ID token
(`AuthRepository.signInWithGoogle`); no web page or redirect is involved.

1. **Google Cloud** (console.cloud.google.com; the Firebase project is fine): *Google Auth
   Platform → Branding*: app name *Kuzu Help* and a support email (a logo is optional,
   and waits for Google's review). Under *Audience*, **Publish** the app, or only the test
   users listed there can sign in.
2. *Clients → Create client*, three times:
   - **Web application** (name it e.g. *Supabase*). Its Client ID goes into
     `GOOGLE_WEB_CLIENT_ID` in `config/dev.json`; it and its Client secret go into Supabase
     (step 3). Both phones ask Google for tokens meant for this client.
   - **Android**: package name `bt.kuzuhelp.app` and a SHA-1 fingerprint. Make one per key
     the app is signed with: the debug key (`keytool -list -v -keystore
     ~/.android/debug.keystore -alias androiddebugkey -storepass android`), the upload key in
     `android/key.properties`, and Play Console → *Test and release → App integrity → App
     signing key*. Nothing from these goes into the app.
   - **iOS**: bundle ID `bt.gov.kuzuhelp`. Its Client ID goes into
     `GOOGLE_IOS_CLIENT_ID`, and its *iOS URL scheme* (`com.googleusercontent.apps.…`)
     replaces `com.googleusercontent.apps.YOUR-IOS-CLIENT-ID` in `ios/Runner/Info.plist`.
     (The iOS app was `bt.kuzuhelp.bhutanServices` before; an iOS client made for that
     only needs its Bundle ID changed, and keeps its Client ID.)
3. **Supabase** → Authentication → Sign In / Providers → **Google**: turn it on. *Client
   IDs*: the Web client ID, a comma, then the iOS client ID. *Client Secret*: the Web
   client's secret. Leave *Skip nonce checks* off (the app sends a nonce). Save.
4. Run the latest `supabase/updates.sql`.
5. Run with the new `config/dev.json`, tap *Log in → New to Kuzu Help? Create an account →
   Continue with Google*, pick an account: you land on the grounds with your Google name.

How it fits the rest of sign-up:
- In the phone apps, Google (and Apple) only make an account when signing up. Logging in with a Google or Apple account
  whose email no account uses says *No account uses this email yet*, as logging in with a
  password does, and makes nothing (the app checks `is_email_registered` before Supabase
  signs in). The website signs it up as a player instead (see the website's notes below).
- The database makes every new account a player, Google's and Apple's too.
- Signing in with Google with an email that already has an account logs into that account
  (Supabase links the two).
- Google accounts skip *Create a password*. They can add one in Settings → *Change
  password* (or with *Forgot password?*) to log in with email too.
- If the button shows an error, check the Web client ID in both `config/dev.json` and
  Supabase, and on Android the SHA-1 of the key the app was signed with.
- **Works for you but not for others?** In order of likelihood:
  1. *Google Auth Platform → Audience* still says **Testing**: only the test users listed
     there can sign in (everyone else sees *Access blocked*). Press **Publish app**.
  2. Android phones that installed the app from Google Play: Play re-signs it with its
     *App signing key*, so that key's SHA-1 needs an Android client too (step 2). Your own
     phone, run from your computer, uses the debug or upload key instead.
  3. The website at an address its Web client doesn't list (*Authorized JavaScript
     origins*, below), such as `https://www.…` next to the bare domain.
  4. The website opened inside Facebook, Messenger, WeChat or another app's own browser:
     Google refuses those, so the button says to open the page in Chrome or Safari.

## Continue with Google (and Apple) on the website

The website signs in with Google the way the phones do: Google gives the page an ID token,
and Supabase logs in with it (`AuthRepository.googleAccountsOnWeb`, then
`signInWithGoogleAccount`). In a browser Google asks for its own button (Google Identity
Services), so the log in page shows that instead of the app's. It opens Google's window,
and then all is as on the phones: the same check that the account exists, the same roles.
Supabase needs no Client Secret for this. It needs one setting once:

- **Google Cloud** → Credentials → the **Web client** (the `GOOGLE_WEB_CLIENT_ID` in
  `config/dev.json`) → *Authorized JavaScript origins*: add every address the website runs
  at, e.g. `https://<your-website>`, and for testing both `http://localhost` and
  `http://localhost:8080`. Save; it can take a few minutes to apply. Without it the browser's
  console shows `The given origin is not allowed for the given client ID`, and Google's window
  shows an error.

Run it locally on that port, so the address stays the same:

```bash
flutter run -d chrome --web-port 8080 --dart-define-from-file=config/dev.json
```

(Not port 5000: on a Mac, AirPlay Receiver uses it.)

Notes:
- On the website a sign-up is always as a player (it is the sports side). So there, unlike
  in the phone apps, logging in with Google or Apple with an email no account uses signs
  it up as a player instead of saying *No account uses this email yet*.
- Where Google's button can't work, the website shows the app's own button, which says
  why when tapped: inside another app's browser, or when the browser blocks Google's
  script (Brave, some ad blockers) or it doesn't load within 15 seconds.
- **Apple** on the website goes to Apple's own page through Supabase and back
  (`AuthRepository.signInOnWeb`). It needs Supabase's Apple provider to have a Services ID and
  secret key for the web, and the website's address in Supabase → Authentication → URL
  Configuration → *Redirect URLs*; then set `"APPLE_ON_WEB": true` in `config/dev.json` and
  the website shows *Continue with Apple* too.

## Sign in with Apple (iPhone)

App Review asks apps that offer Continue with Google to offer Sign in with Apple too
(guideline 4.8), so iPhones show **Continue with Apple** above the Google button; Android
doesn't. It works like Google: Apple's own sheet, then Supabase gets the ID token
(`AuthRepository.signInWithApple`).

1. **Apple Developer**: the App ID `bt.gov.kuzuhelp` needs the *Sign in with
   Apple* capability. `ios/Runner/Runner.entitlements` asks for it, so Xcode adds it when
   it signs the app (automatic signing).
2. **Supabase** → Authentication → Sign In / Providers → **Apple**: turn it on. *Client
   IDs*: `bt.gov.kuzuhelp`. Leave the secret key empty (only signing in on the
   web needs it). Save.
3. Test on a real iPhone that is signed in to an Apple ID.

Notes:
- New accounts get their role as Google ones do (`claim_signup_role`), and skip *Create a
  password*.
- Apple shares the person's name only the first time they use their Apple ID with the app,
  and not in the token; the splash saves it to their profile then. If they chose not to
  share it, the profile has no name until they add one in Settings → Edit profile. To try
  a first sign-in again, remove Kuzu Help under *Sign in with Apple* in the iPhone's Apple
  Account settings.
- With *Hide My Email*, the account's email is a `…@privaterelay.appleid.com` address.
  Supabase's emails (the *Forgot password?* code) only reach it once Supabase's sending
  domain is added under Apple Developer → Services → *Sign in with Apple for Email
  Communication*. Apple accounts don't need a password, so this only matters to someone
  who wants to add one.
- Deleting an account doesn't revoke its Apple sign-in (that needs the secret key and a
  call from a server); the person can remove it in their Apple Account settings as above.

## One-command release (both stores)

```
scripts/release.sh
```

raises the build number in `pubspec.yaml` (1.0.0+6 → 1.0.0+7), cleans, builds the Android
app bundle and uploads it to Google Play, then builds the iPhone app and uploads it to App
Store Connect. If one store fails, the other still goes ahead, and the summary says how to
retry. Before changing anything it checks everything below is in place.

- `scripts/release.sh android` or `scripts/release.sh ios`: one store only.
- Google Play gets a **draft** release on the production track, which you roll out in Play
  Console. `--rollout` sends it for review instead, to roll out once Google approves it;
  `--track internal` (or `alpha`, `beta`) uses a testing track.
- `--no-bump` keeps the build number, to retry a store whose upload failed.
- `--dry-run` checks everything and shows what it would do, without changing anything.
- Apple has no 'release' step here: once the build is processed, pick it on the version's
  page in App Store Connect → *Add for Review* → *Submit*, as below.
- Commit `pubspec.yaml` afterwards, so the next release counts on from the new number.

Once, for the Google Play upload (`scripts/play_upload.mjs`, which needs Node.js 18 or newer):

1. Google Cloud console (the Firebase project is fine) → *APIs & Services* → enable the
   **Google Play Android Developer API**.
2. *IAM & Admin → Service accounts → Create service account* (no roles needed), then on it
   *Keys → Add key → JSON*. Save the file as `~/.kuzu-help/play-service-account.json`,
   outside the project (or set `PLAY_SERVICE_ACCOUNT` to where it is). Keep it private:
   it can publish the app. Never put it in git.
3. Play Console → *Users and permissions → Invite new users*: the service account's email
   (`…@….iam.gserviceaccount.com`), with Kuzu Help's permissions to **release to
   production** and **release apps to testing tracks**. It can take a few minutes to work.

The iPhone upload uses Xcode's signed-in Apple ID, as in *iOS release build* below.

## Android release build (Google Play)

Release builds are signed with the upload key named in `android/key.properties`
(gitignored), which points to a keystore kept outside the project. **Back up both the
keystore and `key.properties`**: every Play Store update must be signed with this key.
Without `key.properties`, release builds fall back to the debug key, which Play rejects.

Raise `version:` in `pubspec.yaml` before each upload (the number after `+` must go up
every time), then:

```
flutter build appbundle --release --dart-define-from-file=config/dev.json
```

Upload `build/app/outputs/bundle/release/app-release.aab` in the Play Console. To install
on a phone directly instead, build an APK with `flutter build apk --release` and the same
`--dart-define-from-file`.

## iOS release build (App Store)

The App Store app is published by team `6E2JNTTC36`, *G2C Office, Royal Government of
Bhutan*, which the App Store shows as the seller; the Apple ID gagenghaley123@gmail.com is
a member. Making the app in App Store Connect needs the *Admin* or *App Manager* role in
the team, and signing for the App Store needs a distribution certificate (or access to
cloud-managed ones): the team's Account Holder can give these in App Store Connect →
Users and Access. Xcode signs automatically: sign in with that Apple ID in Xcode →
Settings → Accounts. The app is iPhone only (iPads run the iPhone version). iPad can be
added later, but not removed once released.

Once:

1. Open `ios/Runner.xcworkspace` in Xcode, select *Runner* → *Signing & Capabilities*, and
   check the team is *G2C Office, Royal Government of Bhutan* with no errors. Xcode adds
   Push Notifications and Sign in with Apple to the App ID `bt.gov.kuzuhelp`.
2. **App Store Connect** (appstoreconnect.apple.com): the app is *Kuzu Help* (Apple ID
   6818068893, SKU `kuzuhelp-ios-001`) with bundle ID `bt.gov.kuzuhelp`. The two must
   match, or Xcode can't find the app and tries to make a new one.
3. Fill in the listing, much as in the Play Console: description, keywords, support URL,
   **Privacy Policy URL** (https://kuzuhelp.com/privacy: `privacy.html`, published with the
   website; the old copy in the public `kuzuhelp-privacy` repo isn't kept up to date),
   category (Sports), age rating, price (free), and **App Privacy** (see *App Store
   listing and App Privacy* below: nothing is used to track anyone). Screenshots: at least
   one of a 6.9-inch iPhone (e.g. the iPhone 16 Pro Max simulator).
4. *App Review Information*: reviewers can't receive the email code, so give them an
   account that already has a password (email and password), and say in the notes what
   to try (browsing and booking a ground without logging in first, Find a match,
   Tournaments, and that sign-up is by email code).

Each release: raise `version:` in `pubspec.yaml` as for Google Play (the number after `+`
must go up for every upload to App Store Connect too), then:

```
flutter build ipa --release --dart-define-from-file=config/dev.json
```

`flutter build ipa` only builds; it doesn't upload. To upload from the terminal (it signs
in as the Apple ID in Xcode → Settings → Accounts; `ios/UploadOptions.plist` says where to):

```
xcodebuild -exportArchive -archivePath build/ios/archive/Runner.xcarchive -exportOptionsPlist ios/UploadOptions.plist -exportPath build/ios/upload -allowProvisioningUpdates
```

It ends with *Upload succeeded* and *EXPORT SUCCEEDED* (a warning about a missing dSYM for
`objective_c.framework` is harmless). Or upload `build/ios/ipa/*.ipa` with Apple's
*Transporter* app, or open `build/ios/archive/Runner.xcarchive` in Xcode → *Distribute App*
→ *App Store Connect*.
Once it has been processed (up to about 30 minutes), install it from **TestFlight** on your
own iPhone and check it, then on the version's page pick the build → *Add for Review* →
*Submit*. Review usually takes a day or two.

## App Store listing and App Privacy

What the store listings say (App Store Connect → the app → the version's page; Play Console
→ Main store listing). Apple refuses a description that names other platforms, so it
doesn't mention Android.

- **Subtitle** (30 characters at most): Book sports grounds in Bhutan
- **Promotional text**: Find a free time at a futsal, football, basketball or badminton
  ground near you and book it in a few taps. Find a team to play, and follow tournaments.
- **Keywords**: futsal,football,basketball,badminton,ground,turf,booking,Bhutan,Thimphu,tournament,match
- **Description**:

  ```
  Kuzu Help is the easy way to play sport in Bhutan.

  BOOK A GROUND
  • Futsal, football, basketball and badminton grounds near you, with prices, photos and reviews
  • See free times for the week ahead and book a whole slot in a few taps
  • Pay at the ground, or send an advance by mBoB or mPay
  • Hear the moment the ground confirms your booking
  • Play tonight: every time still free today, in one list
  • How far each ground is, and directions

  FIND A MATCH
  • Have a ground but no one to play? Ask for an opponent
  • Or ask to play a team that needs one

  TOURNAMENTS
  • Fixtures, tables, results and top scorers
  • Register your team, or run your own tournament at a ground

  FOR GROUND MANAGERS
  • Answer booking requests, take bookings by phone, and block time for repairs
  • Hold the same time every week for teams that always play then
  • See the money your ground collects, keep track of equipment, and run tournaments

  Look around grounds and tournaments without an account. Create a free account with
  your email, Google or Apple to book.
  ```

- **Google Play short description** (80 at most): Book futsal, football, basketball and
  badminton grounds in Bhutan.

**App Privacy** (Account Holder or Admin only). Nothing is used to track anyone: answer
**No** to "used for tracking" for every type, and no App Tracking Transparency is needed.
Every type below is linked to the user.

| Data type | Used for |
| --- | --- |
| Name, Email Address, Phone Number | App Functionality |
| Coarse Location (the dzongkhag of a tap on Call or WhatsApp) | App Functionality, Analytics |
| Precise Location (a manager marking where their ground is) | App Functionality |
| Photos or Videos (profile photo, ground photos, team logos, receipts) | App Functionality |
| Other User Content (reviews, booking notes, teams and squads) | App Functionality |
| Purchase History (bookings and their prices) | App Functionality |
| User ID | App Functionality |
| Device ID (the push token; visitors' random ID) | App Functionality, Analytics |
| Product Interaction (taps on Call and WhatsApp, bookings) | App Functionality, Analytics |

Not collected: Contacts, Emails or Text Messages, Physical Address, Other Contact Info,
Crash Data, Performance Data, Health, Financial Info, Browsing or Search History.

**Age rating** (App Information → Age Ratings): no In-App Controls: *Parental Controls*
and *Age Assurance* are None.

## Platform settings to add after step 2

**android/app/src/main/AndroidManifest.xml**
- `<uses-permission android:name="android.permission.INTERNET"/>`
- A `<queries>` block declaring the `tel` and `https` intents (see the url_launcher README),
  otherwise Call and WhatsApp buttons can silently fail on Android 11+.
- Camera / photo permissions as listed in the image_picker README.

**ios/Runner/Info.plist**
- `NSCameraUsageDescription` and `NSPhotoLibraryUsageDescription` (see image_picker README).
- `LSApplicationQueriesSchemes` with `tel` and `https`.

## Folder guide

| Folder | Contains |
| --- | --- |
| `lib/core` | Supabase client, theme, routes, constants, all display strings, utilities |
| `lib/features/auth` | A1–A5: splash, welcome, login, verify code, set password; 'account deactivated' |
| `lib/features/grounds` | Sports grounds: venues, the area players look in and the record of who got in touch, booking a ground, My bookings, venue reviews; the ground manager's home, grounds, bookings and blocked time; subscriptions and billing; the ground's inventory (equipment, lending, what to buy; `logic/inventory_catalogue.dart`: what grounds usually have); opponents (posting a game that needs one, Find a match, asking to play) |
| `lib/features/tournaments` | Tournaments: their public pages, registering a team, players organizing their own (asking a ground's manager for the ground, who agrees or declines), and running one (setup, entries and payments, groups and the draw, fixtures, results, winners, officials, exports); `logic/` plans fixtures and works out tables, knockouts, suspensions and stats |
| `lib/features/profile` | D1: settings, edit profile, change password, logout, delete account |
| `lib/features/admin` | Sports venues (with Ground applications and Grounds to invite), Billing, Users (deactivate, delete), Contacts and bookings |
| `lib/features/notifications` | The bell (unread count) and the Notifications screen |
| `lib/shared` | Models and reusable widgets |
| `lib/web` | The website in a wide browser window: its landing page, frames, sidebar, theme and typeface (only the web build uses it; phones and narrow windows get the app's screens) |
| `web/fonts` | The website's typeface, Inter (SIL Open Font License), cut down to Latin letters. The website serves it, so the phone apps don't carry it; they stay in Plus Jakarta Sans (`assets/fonts`) |
| `web/badges` | Google Play's and the App Store's own badges, for the website's "Get the app" section, footer and phone-browser card. The store links they open are in `lib/web/web_get_app.dart` (`AppStores`) |
| `supabase/` | `schema.sql` (run once on a new project), `updates.sql` (run after it; safe to re-run), and the Edge Functions: delete-account (Settings → Delete account), send-push (push notifications), send-invoice (payment invoices by email), send-tournament-email (tournament news to teams' captains), create-venue-manager (ground managers' accounts) and review-venue-application (approving grounds sent from Register your ground, and emailing their login) |
| `scripts/` | `release.sh`: build and upload to both stores in one command; `play_upload.mjs`: its Google Play upload; `build_web.sh`: the website's build on Cloudflare; `build_seo_pages.mjs`: its pages for Google (see Showing up on Google); `ground_leads.ts`: grounds to invite, found with Claude (see Finding grounds to invite); `build_logo.mjs`: the logo, and every icon and launch screen drawn from it |
| `.github/workflows/` | `backup.yml`: the weekly backup to Cloudflare R2 (see Backups); `rebuild-site.yml`: the website built again every night, for new grounds' pages (see Showing up on Google) |

Each feature has `screens/` (display only), `providers/` (Riverpod state) and
`data/` (the only files that talk to Supabase).

## Rules for every screen
- Loading indicator while data loads; friendly error with a Retry button.
- All display text lives in `lib/core/strings/app_strings.dart` (Dzongkha later).
- Every upload goes to `<user-id>/filename` via `storage_paths.dart`.
