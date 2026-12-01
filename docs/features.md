# Health Pro: features by role

Health Pro is one platform for every kind of health and wellness business in Bhutan (gyms, swimming pools, cycling, fitness centres, sports facilities, wellness centres and more), on the website (installable on a phone) and the Android and iOS apps. People sign up once and join any of them with the same account. Every type of organisation is run the same way: packages, members, check-in, classes and trainers, so wherever this document says "gym", it also means a pool, a cycling club or any other type. This document lists every feature that is built today, grouped by who uses it. For each feature: where to find it, what it does, and what to check when testing.

Gym roles below show the default rights. An organisation can change what each role allows, and the Owner always has everything.

Last updated: 1 December 2026 by Gagen

## Before you start testing
- **Website:** https://myhealthpro.pages.dev (works on a computer and in a phone's browser).
- **Test accounts** (sign in with the email and its 6-digit code):
  - **Super admin** (can do everything): test.superadmin@example.com, code **123456**
  - **Health Pro administrator:** test.admin@example.com, code **123456**
  - **Owner** of "Health Pro Test Gym": test.owner@example.com, code **123456**
  - **Manager:** test.manager@example.com, code **123456**
  - **Front desk:** test.frontdesk@example.com, code **123456**
  - **Trainer:** test.trainer@example.com, code **123456**
  - **Member** with 3 months of the Monthly package: test.member@example.com, code **123456**
- **Gym membership switch:** while the gym service is turned off (Admin → Services on/off), only the super admin and the administrator see the gym pages.
- **Test services (live for now):** 39 verified test places in 13 dzongkhags, at least two of every service type and five for cycling, with packages and classes. Each name ends "(Test)", the phone numbers can't be called and the payment details say not to pay. Any member can find them in Find services and ask to join; the super admins own them all, so they answer the requests at the front desk. When testing is done, run `supabase/remove_test_services.sql` in the SQL editor: it takes the places away with everything members did there.
- **Real biking businesses to invite:** Firefox Tours, Xplore Bhutan, Heavenly Bhutan Travels and Wind Horse Tours wait in Admin → Venues to verify, with only what their own websites say (no packages). Verify one only after it agrees to join; decline it otherwise.
- **Needs setting up first:** Continue with Google, push notifications, emails and Ask AI only work once they're switched on for the project. A missing Google button, or "Ask AI isn't set up yet", isn't a bug.
- **Dates** are Bhutan time. A package that ends on a day still lets the member in on that day.
- **Reporting a problem:** say which account, which page, the steps, what you expected and what happened, phone or computer, and add a screenshot.

## Everyone (no account needed)

### Welcome page
**Where:** open the website.
- **Top bar:** solid white (nothing shows through it), with only the logo close to the left edge and **Log in / Sign up** at the far right, even on a big desktop screen. No Ask AI, light or dark, Register as a professional or search here: finding a service is on Services, and registering as a professional is in the footer and at the bottom of the page. With large text the button shrinks to fit.
- **Colours:** always the white (light) theme, even on a device left on dark, in the logo's green (what's active, the main buttons, highlights) and blue (other buttons).
- **The top:** right under the top bar, about three quarters of the screen tall, so the map below starts to show. The moving photos fill the whole left half, edge to edge, and keep going round (Pause stops them); nothing is written on them (no words, no sample member card or check-in), and the slide controls sit at their bottom left: a small, dark see-through bar with white writing and lime touches (the slide number, its name, a lime line for each slide, the arrows) and a round Pause button beside it. On the right, plain solid green (no lines drawn on it): "Better mind." in large white letters and "Stronger body." in large lime letters under it, with a hand-drawn line under "Stronger body."; there is no "Right near you." Then "Hand-picked gyms, meditation centres, spas and active communities, right in your neighbourhood." in white. On the line between the two halves, just past the middle, the photos fade slowly and smoothly straight into a deep green (no white strip between them), which lightens into the green under the words. On a phone: the photos across the whole width (shorter than before, nothing written on them), fading straight into the green part, which starts with "Better mind. Stronger body." As the page opens the words come alive: each phrase rises up out of its own line, one after another, and its full stop lights up; the hand-drawn line is drawn in under "Stronger body."; the sentence under it appears word by word in a lime wave that settles to white; the pin by "Where are you looking?" drops in with a little bounce. Every few seconds a soft light glints across "Better mind. Stronger body." With Reduce motion on, the words are simply there and nothing moves.
- **Where are you looking:** one drop-down of areas. In Thimphu it always lists Babesa, Changzamtog and Motithang, and every new area appears by itself as soon as a place is registered there; under them the other dzongkhags with places. Each time the page opens it asks for your location (your browser or phone shows the question, unless you already answered). Once allowed, it uses the dzongkhag you are actually in ("Where in Paro are you looking?") and chooses the area nearest you (marked with an arrow). Until then, or if you say no, it names no place ("Where are you looking?"), lists Thimphu's areas, shows "Choose your area", and offers Use my location at the top of the list. Your location stays on your device.
- **What Health Pro has, on the green:** under Explore services, round 3D pictures of the first kinds of service that have places (kinds sharing a picture show it once) and a "+13" circle for the rest, beside "41 places on Health Pro" (the number counts up as the page opens) and "18 kinds of service in 13 dzongkhags". Real numbers only; nothing shows until places are registered. Pointing at a picture lifts it and names its kind. The green stays plain: only a very soft darker shade drifts slowly behind the words (so they stay easy to read), resting once you scroll past the top.
- **Your town on a map:** the next thing as you scroll down, a dark green card in the same greens as the top: a night-time map of your town drawn from its real streets and rivers (from OpenStreetMap, credited in its corner), tilted back into the distance. It shows the town of the area the page is showing: where you are once your location is known (the nearest of the dzongkhag's main towns, such as Gedu or Phuentsholing in Chhukha), or the area you chose. Until then (or if you say no, or are outside Bhutan) it names no town: it says "Bhutan's most flexible fitness membership" over Thimphu's streets, and changes to your town as soon as your location is known. A large glossy map pin with the Health Pro heart stands over the town centre (tap it: Services), and a smaller pin on every place registered (and verified) on Health Pro, at the spot it was registered at, smaller the farther away. Each pin shows its service type's icon in that type's colour, as set in Service types (point at one to see its name and type; tap it to open its page). Every place in the area shown gets a pin: when they spread beyond the town (a place out of town, or a whole dzongkhag chosen), the map draws back and centres among them until all are on it; pins that would sit on top of each other are moved just apart. A new place appears by itself once it is verified. Under them, "HEALTH PRO", "Paro's most flexible fitness membership" (the town's name in lime) and a glass pill: "8 places on Health Pro in Paro · Explore" (across Bhutan before the area is known; tap it: Services). As it comes into view the map settles and the pins drop in one after another; choosing another area fades in that town's map; every two seconds the town's heart beats: the large pin pulses twice, a ring spreads out under it and light runs out from the centre along the main roads. The map drifts a little against the page as you scroll, and a soft light follows the mouse over it. With Reduce motion on, nothing moves.
- **What are you looking for:** under it, a numbered card (01, 02...) for every type of service (Gym, Swimming Pool, Massage...), in the order set in Service types. Each shows a 3D picture that goes with the type's icon (or its cover photo, when one is set), its name and description, and how many places there are in the area chosen ("2 places in Olakha", "None in Olakha · 1 elsewhere") or all told. Tapping one opens that type's places, already in that area. Beside the title, how many places, kinds of service and dzongkhags Health Pro has, with a thin line between them, counting up as you scroll to them.
- **Motion:** no moving ribbons of service names under the top any more (taken out); cards rise into place one after another as you scroll; each card's 3D picture floats up and back every two seconds, in a wave along the row; pointing at a card lifts it, fills in its number and its arrow, and raises the picture; a soft light in the card's colour follows the mouse over it and lights up the card's edge nearest the mouse. All of it stands still with Reduce motion.
- **Big screens:** the page fills out on a large desktop screen instead of sitting in a narrow middle column; the service cards go up to five in a row.
- Then About, How it works, Plans and FAQs.
- **Last call:** a large navy card over Bhutan's snow peaks: a "GET STARTED" tag, "Ready to transform your fitness journey?" ("fitness journey?" in lime), the line under it, and two buttons of the same size: **Join Now** (green) and **Run a gym? Register it** (white outline). The buttons sit beside the words on a computer and under them on a phone. The peaks settle slowly into place as the card comes into view.
- **Back to top:** once you scroll past the top, a round white button with an up arrow appears at the bottom right; the green ring round it fills as you go down the page. Tapping it glides back to the top; pointing at it turns it green.
- Then the footer.
- **Check:** the top bar is solid white and shows only the logo and Log in / Sign up; the photos fill the left half to the window's edge and never stop by themselves; the top ends about three quarters of the way down the screen and the map starts to show under it; nothing is written on the photos; "Better mind." (white) and "Stronger body." (lime) are at the top of the green and there is no "Right near you."; on opening, the phrases rise in one by one, their full stops light up, the line draws in under "Stronger body." and a glint crosses the words every few seconds (none with Reduce motion); the right side is plain solid green (no white lines) with white words, and the photos fade straight into deep green on the line between, with no white strip; the slide controls are a small dark bar with white writing and lime lines; there is no thin line where the photos meet the green; scrolling down shows a smaller dark green map card with "Bhutan's most flexible fitness membership" until your location is known (no town named), then your own town (in Thimphu: "Thimphu's...") (in Paro: "Paro's..." and Paro's streets), the Health Pro pin over the town centre and a pin on each place there (every one, with its type's icon; a place out of town pulls the map back so it shows), the count pill under the words, light running along the roads every two seconds, and tapping a pin opens that place; no moving ribbons under the top; the drop-down lists Babesa, Changzamtog and Motithang, plus any area a new place is registered in; in the light theme the buttons, stripes and highlights are the logo's green and blue, not orange; in Thimphu it says Thimphu, in Paro it says Paro; before the location is known, or after saying no, it just says "Where are you looking?" (no place named) with "Choose your area"; choosing an area changes every card's count; the area carries over to Services; a type with no places says "Coming soon"; under Explore services the round pictures and real counts show (nothing before places are registered) and the count goes up from 0; the lights on the green drift slowly and stand still with Reduce motion; pointing at a service card, a light follows the mouse; on the last card both buttons are readable and the same size; the back-to-top button appears only once the top is out of sight and takes you back up.

### Services
**Where:** Welcome page → a type's card; for members, menu → Services.
- **Choose a service:** at the top, a box that lists only the services that have places (with how many), and All services. Typing in its search only narrows that list; you can't type a service of your own. Picking one opens its places.
- **First, the kind of service:** a card for each type (Gym, Fitness Centre, Swimming Pool, Cycling, Sports Facility, Wellness Centre...) with how many places there are and the nearest. A type with none yet says "Coming soon". "See all places" lists every type together.
- **Your location:** the page asks for it when it opens (once). Once allowed, it shows only places within 25 km of you, nearest first; change that to 5, 10 or 50 km or Anywhere. If there are none that near, it says how many are further away, with "Look anywhere". Without your location, every place is shown.
- **Then the places of that type:** each with its cover photo, price range (from its packages), Open now (Bhutan time) and how far it is. Choose a service at the top switches to another type (there is no row of service chips).
- **Narrow it down:** search by a place's name or town, a service (from what the places offer: their facilities, packages and classes), a dzongkhag and then an area in it, a budget (only places with a package at or under it), and sort by price or name.
- **Check:** only verified places are listed; a turned-off type isn't offered; Open now matches the place's hours; Choose a service doesn't list a type with no places; All services lists every type, each saying what it is.

### A gym's page
**Where:** tap any place in the list (a gym, a pool, a cycling club...).
- Photos, video links and a promotional video, facilities, opening hours for the week, contact person, phone, WhatsApp and email.
- Packages and prices, trainers, classes with places left, and reviews.
- A map with Directions (opens Google Maps) and Bigger map.

### Trainer profile
**Where:** a trainer on a gym's page.
- About them, specialties, years of experience, photo, certificates, the gyms they train at with their weekly times, and reviews.
- **Check:** only trainers verified by at least one gym are public.

### Health Pro assistant (Ask AI)
**Where:** the Ask AI button, bottom right of every page (not on the Welcome page, nor on sign in, sign up or the code pages).
- Answers questions about Health Pro: finding and joining a gym, checking in, putting a gym on Health Pro, accounts.
- "Gyms in Paro?" lists the verified gyms there.
- The suggested questions answer straight away. Typed questions: 15 a day per account (or per network without an account).
- **Check:** the button is hidden on pages with a Save bar at the bottom.

### Sign up and sign in
**Where:** Sign up / Sign in on the Welcome page, and "Sign in to join" (or to apply as a trainer, or to book a class) on a gym's page.
- **Opens as a side panel:** on a computer, Sign in and Sign up slide in from the right over the page, which dims behind it. No Ask AI button on these pages. Register here / Sign in here swap inside the same panel; the emailed code opens over it with a Back arrow. Close (X), a click on the dimmed page or Esc goes back to the page. On a phone, or from a link, it is the full page as before.
- **Sign up:** Join as Member or Join as Trainer, then email; a 6-digit code is emailed to confirm it.
- **Choose your 6-digit code** to sign in with from then on, or skip and sign in with emailed codes.
- **Sign in:** email and your code; "Email me a code instead"; "Forgot code?" to set a new one.
- **Continue with Google** (when switched on): asks for a phone number once (can be skipped).
- **Install app:** on Android, Chrome or Edge it opens the install window; on iPhone it shows the steps (Share → Add to Home Screen). It hides once installed.

## Every signed-in person
- **Notifications:** the bell at the top of every page. Health Pro asks "Turn on notifications?" once a session after sign-in ("Not now" waits two weeks). The Notifications page turns push on or off for this device. Signing out turns it off on that device. On iPhone, push needs the installed app (iOS 16.4 or later).
- **Search** ("Search anything…" in the top bar): pages, shortcuts and records such as members and packages, as your role allows.
- **Account menu:** My details (edit), Light or Dark theme, Delete account, Sign out. Every page is white (light) by default, on every device, even a phone set to dark; dark only after you choose it here or with the light/dark button.
- **Side menu:** folds to icons on a computer, a drawer on a phone. Each service shows your role in it; with several gyms, a switcher picks the gym.

## Member

### My dashboard
**Where:** menu → My Health Pro → My dashboard (where members start).
- Your personal QR code, which works at every gym: Enlarge (for the scanner), Copy, Share, Save picture.
- My details (with Edit), Latest updates, and My services: each place you've joined with its package, days left, visits in the last 7 days, requests.
- What needs your attention: a package ended or ending within a week, a payment waiting or not found.
- **Get a new QR code** makes the old one stop working at every gym.

### Join a gym
**Where:** scan the gym's QR code, or open the gym's page → Ask to join. The same for a pool, a cycling club or any other place: one account joins as many as you like.
- Choose the package you'd like and add a note. The gym is told and the request waits for them.
- You're told when they add you or decline (with their note). Requests left for 30 days close by themselves.
- If the desk registered you with the same email, your account picks up that membership once your email is confirmed.

### My services
**Where:** menu → My services.
- **Services you've joined:** a card for every place you belong to (a gym, a pool, a cycling club...), each with its kind (icon and colour), name, place, and how your package stands there (days left, last day, paused, ended, or no package yet).
- Tap a card to see that place in full below: photos, contact, facilities, trainers, videos, hours and map, beside your membership there (package, days left, member code, trainer).
- When paused: "Paused until …", when you can check in again and until when your package runs.
- **Check:** every place you've joined has a card; the one shown in full is marked.
### Pay online
**Where:** My dashboard → My services → Pay online.
- Choose the package and months, scan the gym's bank QR code in your bank app, pay, then enter the journal number (JRN).
- The gym confirms it (the package starts) or marks it Not found with a note. You're told either way.
- **Check:** only one payment can wait at a time; the same journal number is refused a second time at a gym.

### Receipts
**Where:** My services → Receipts.
- Your last 10 receipts, to print or share.

### Classes
**Where:** My services → classes; or a gym's page.
- Book a class up to two weeks ahead, before it starts. Cancel your own place before it starts.
- Members-only classes need a package that covers that day and no pause. Classes open to everyone can be booked by anyone signed in.
- You get an email and a notification when you book, when the class changes, and when the gym cancels your place.
- **Check:** a full class can't be booked; a cancelled date shows "Cancelled" and can't be booked.

### My trainer
**Where:** My dashboard → My services → Choose / Change trainer.
- Choose a trainer at each gym. The old and new trainer are told.
- Review a trainer (stars and a comment) once they've been your trainer.

### Progress, goals and plans
**Where:** My services.
- **Log my weight** and other measurements (height, body fat, chest, waist, hips, arm, thigh).
- **My progress:** weight now, change since the first entry, BMI with its band, and a weight chart.
- **Goal:** what you're after, target weight and day, how active you are; it works out daily calories and protein.
- **My plans:** workout and diet plans from your trainer or the gym. You're told when a plan is given or changed.
- Suggestions on what to do next, and a reminder to log your weight after 30 days without.

### Reviews and notifications
- Review your gym on its page.
- Notifications you get: join request answered, payment confirmed or not found, package ending (on the gym's reminder days and the last day), pause and resume, removed from a gym, class bookings and changes, plans, trainer changes, a birthday wish.

## Trainer

### Trainer profile
**Where:** menu → Me → Trainer profile.
- Name as members see it, what you do, about you, specialties, years of experience, photo, and certificates (a photo of each).

### Train at a gym
**Where:** Trainer profile → Train at a gym.
- Ask a gym to verify you. The gym checks your certificates and verifies or declines with a note; you're told.
- One gym declining doesn't affect the others. You or the gym can make you inactive there; the gym can make you active again.

### My week
**Where:** Trainer profile → My week.
- Your days and times at each gym. Times can't overlap across gyms.
- **Check:** a gym sees your times elsewhere only as "Not available", never the other gym's name.

### Attendance
- The front desk scans your QR code at Check-in, or taps Mark arrived. One record per gym per day ("Already marked today" after that).
- You see your attendance at every gym on your own page; each gym sees only its own.

### My members
**Where:** menu → My members.
- Each member you train: package, latest weight and plans; open one to:
  - record measurements and set their goal;
  - give a workout or diet plan (meals and foods from the shared food list), start from a gym template, or keep a plan as a template for the gym;
  - **Draft with AI** fills the plan form from the member's numbers and goal for you to check (10 drafts a day).
- You're told when you get a new member, when a member changes trainer, and when a member's weight hasn't moved toward their goal for 3 weeks.
- Members who've trained with you can review you; you're told.

## Front desk (gym staff)
Default rights: Check-in, Members, Register member, payments at the desk, Classes, Trainers. No income, expenses, packages, stock, staff or settings.

### Dashboard
**Where:** the gym's menu → Dashboard.
- Today's numbers, what needs attention, packages ending soon (with a WhatsApp reminder button), and birthdays in the next 7 days (with a WhatsApp wish on the day).

### Check-in
**Where:** Front desk → Check-in.
- Scan the member's QR code with the camera or a USB scanner, or type their 6-character member code.
- **Checked in:** photo, days left and medical notes. **Not checked in:** the reason ("…'s package ended on …") and a Renew button.
- A paused member is refused ("…'s membership is paused until …").
- A person who isn't a member here yet: **Add to this gym** opens Register member filled in with their details.
- A verified trainer's QR code records **Trainer arrived** instead.
- **Check:** an ended package is refused; one ending today is let in; a member with an online payment waiting shows it here.

### Register member
**Where:** Front desk → Register member.
- The member's form: name, phone, email, dzongkhag, gewog, village, occupation, emergency contact, blood group, date of birth, date of joining, medical issues.
- Photo with the webcam or phone camera (Retake), or Upload.
- Package, months (1 to 24), amount paid, and an offer or a lower price with a reason.
- The expiry date is worked out, not typed: the same date N months later.
- After saving: the QR card (Download, Share, WhatsApp) and the receipt.
- **Check:** joining 8 Nov 2026 for 3 months expires on 8 Feb 2027.

### Members
**Where:** Front desk → Members.
- Search, status filters with counts, sort, table or cards, Export to Excel.
- "Ending in 7 days" and "Ended" lists with a WhatsApp reminder button; it shows "Reminded yesterday" for a week.

### A member's page
**Where:** tap a member.
- Edit details, New card (the old card stops working), receipts, history, progress and plans, assign a trainer, birthday wish.
- **Renew:** starts on the day the current package ends (so dates don't drift), or today if it has already ended. The receipt opens straight after.
- **Pause:** 1 to 180 days, from today or later, with a reason; the package end moves by that many days. **Resume** early gives the unused days back; **Take back** undoes a pause that hasn't started.
- **Delete member:** takes them off this gym; their account and other gyms stay, and payments stay in income. An active membership shows a red warning and needs a tick before Delete anyway. An online payment waiting must be confirmed or rejected first.
- **Receipts:** every payment has the gym's next receipt number. Print, Save picture, Share or WhatsApp.

### Requests
**Where:** the gym's menu → Requests (each with a count).
- **Join requests:** Add (opens the filled-in form; saving approves it) or Decline with a note.
- **Payments to confirm:** check the journal number with the bank, then Confirm (the package starts) or Not found with a note.
- **Enquiries & trials:** walk-ins and calls: how they heard of the gym, what they're after, a free trial (1 to 30 days), a follow-up day and notes. The count shows follow-ups due today and ended trials. Register fills in their name and phone; registering that phone marks the enquiry joined.

### Classes (bookings)
**Where:** Training → Classes.
- Who's booked each day; book members in, take them out (not once a class is over), register a newcomer from a class.

### Trainers
**Where:** Training → Trainers.
- Trainers asking to join: check certificates, then Verify or Don't verify with a note.
- Each trainer's times here, days here in the last 30, recent arrivals, Mark arrived, make inactive.

### Gym QR code, reports and Ask AI
- **Gym QR code** (Front desk): print it; scanning it opens the gym's page to Ask to join.
- **Reports & analytics:** new members, visits by day and hour, renewal rate, package mix, most regular members, and a summary; Export to Excel.
- **Ask AI** (on the gym's pages): "busiest hours this month?", "who hasn't come in two weeks?", "how do I renew a member?". Answers come as a chart, a list or a link to the page. Front desk gets no money answers. 25 questions a day.

## Trainer (gym staff role)
- Default rights: Check-in, Members, Reports & analytics and Classes, as for the front desk.
- A trainer verified at the gym also gets My members (see Trainer above).

## Manager
Everything the front desk does, plus:

### Memberships & packages
**Where:** Sales & money → Memberships & packages.
- Make and change packages and prices; members on each and times sold. The gym's price range on Services follows them.

### Offers & discounts
**Where:** Sales & money → Offers & discounts.
- Offers as a percentage or an amount off (e.g. Student 10%). The desk picks one when selling.
- The month's discounts with totals; discounts without a reason are flagged. Receipts show the full price and the discount.

### Class timetable
**Where:** Training → Classes.
- Add, change or remove weekly classes: day, time, length, trainer, places, open to everyone or members only.
- **One date only:** change the time, trainer or places for one day, or cancel that day, with a note; Back to the timetable undoes it.
- **Check:** members booked are told by notification and email; removing a class or moving its day cancels the bookings to come.

### Money
- **Payments & income:** 12 months, by payment method, every payment with its receipt; Export to Excel.
- **Expenses & profit:** rent, salaries, equipment, repairs, utilities, supplies, marketing, other; the month's money in, money out and profit, the last 12 months; Export to Excel.

### Suppliers
**Where:** Stock → Suppliers.
- Items, stock and prices from connected suppliers (for now a test supplier); View in the supplier's own system. Nothing is bought here.
- The gym's own inventory (counting its stock) has been taken out. In Roles & permissions the right is called Suppliers.

### Team and settings
- **Staff:** Add staff, choose their role, Make their account.
- **Gym settings:** name, place, phone, WhatsApp, email, contact person, map location, opening hours, facilities, video links, promotional video (up to 20 MB), up to 30 photos.
- **Membership settings:** the bank payment QR code, reminder days (1, 3, 7, 14 or 30 days before a package ends) and who answers join requests (front desk, or owner and managers only).
- **Activity log:** who registered, edited, sold, renewed, took payments, paused, deleted or added staff. Filter by kind, person or name. Nobody can change it.
- **Ask AI** also answers money questions ("revenue by payment method this year?").

## Owner
Everything above, always, plus:
- **Set up your gym / Register another gym:** first choose what you run (Gym, Swimming Pool, Cycling, Wellness Centre... from Service types), then register it; the form suggests that type's facilities. It shows "Being verified" until Health Pro approves it. A new one gets a getting-started checklist on its dashboard.
- **Roles & permissions** (Team & settings): change what each role allows at the organisation's gyms, turn a role off, or make the organisation's own roles.
- **Check:** nobody can give a permission they don't have themselves; a gym always keeps an owner.

## Health Pro admin
**Where:** menu → Administration.
- **Admin home**, plus Overview and Modules (every module of the app and its numbers).
- **Users:** New user, give team roles, turn an account off (it can't sign in until turned on again).
- **Roles & permissions:** Health Pro-wide roles and, under "Whose roles", each organisation's.
- **Organisations:** make new (its name and its **service type**, which has to be chosen), edit, move gyms between organisations (branches of one business). The list shows each one's service type. One made for a newly registered place takes that place's type.
- **Venues to verify:** approve new organisations of every type, or send them back.
- **Master data:** dzongkhags, gewogs and villages: add, rename, turn off.
- **Service types** (also linked from Master data): the kinds of service that can join (eighteen to start: Gym, Fitness Centre, Swimming Pool, Cycling, Sports Facility, Wellness Centre, Yoga & Meditation, Archery, Martial Arts, Trekking & Hiking, Climbing, Racquet Sports, Golf, Sports Academy, Running Club, Physiotherapy & Rehab, Hot Stone Bath, Nutrition & Diet; each one's card says Coming soon until one of its places is verified). Each one is a card on the Services page. Add a type, or change its name, description, icon, colour, cover photo, the facilities its form suggests and its order on Services. "Show before there are any" decides whether its card says Coming soon or stays hidden until the first one is verified. Turn a type off (no new ones; those registered keep it). A type nobody has can be deleted. Changes show on Services straight away: no app update needed.
- **Check:** a turned-off type isn't offered when registering, on Services or for a new organisation; a new organisation can't be made without a service type; deleting a type in use is refused; a type with "Show before there are any" off has no card until one of its places is verified.
- **Services on/off:** turn the gym membership service on or off.
- **App errors:** errors people hit, with the page, how many times and when last seen.
- **Check:** only a super admin can make another super admin; nobody can remove their own super admin.

## Runs by itself every day
- **00:05:** ends packages past their date, sends package-ending reminders (on the gym's reminder days and the last day) and closes requests left for 30 days.
- **08:05:** birthday wishes to members with the app and a package running.
- **08:15:** reminds members to log their weight (after 30 days) and tells trainers when a member's weight hasn't moved toward their goal for 3 weeks.
