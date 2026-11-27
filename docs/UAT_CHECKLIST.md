# CleanCruisers UAT (user acceptance testing) on staging

The team tests the whole customer journey on real phones against the **staging** ShineStaff server
before anything goes live. Nothing here touches the live server, the live database or real customers.

## Setup

| What | Where |
|---|---|
| Staging server | `https://shinestaff-statging.onrender.com` (branch `customer-app-api`, database `shinestaff_staging`) |
| Customer app | staging APK: `--dart-define=API_BASE_URL=https://shinestaff-statging.onrender.com/api/app/v1 --dart-define=DEV_LOGIN=true` |
| Admin and worker site | staging ShineStaff web site (its `/api` goes to the staging server, never live) |
| Customer login | any mobile number, OTP `123456`, no SMS |
| WhatsApp | test mode: messages show in App Catalog & Rules › WhatsApp messages, nothing is sent |

Rules:

- Use team members' own phone numbers as customers. Never a real customer's number or address.
- The staging APK must never be uploaded to the Play Store or shared outside the team.
- The free staging server sleeps when idle: the first action after a pause can take up to a minute.

## Roles

| Role | Who | Uses |
|---|---|---|
| Customer testers (3–5) | team members, different phones (small and large screens, Android 12–15) | staging APK |
| Admin | owner / office | staging admin site |
| Workers (2+) | real workers or team members added as workers | staging worker site on their phone |

## How to record a result

For each case write **Pass**, **Fail** or **Blocked**, the tester's name and the phone model. For a
fail, raise a bug with: case ID, phone and Android version, steps, what you expected, what happened,
a screenshot or screen recording, and the booking ref (e.g. `CC-1234`) if there is one.

Severity: **S1** blocks booking, payment, login or loses data · **S2** a wrong price, status or
message · **S3** layout or wording.

## Test cases

### A. Install and sign in

| ID | Steps | Expected |
|---|---|---|
| A1 | Install the APK, open it | Splash, then the sign-in screen |
| A2 | Enter a mobile number, tap continue | OTP screen; the keyboard does not hide the field |
| A3 | Enter a wrong OTP | Clear error, can retry |
| A4 | Enter `123456` | New number: asks for name, then the car's address. Known number: Home |
| A5 | Kill and reopen the app | Still signed in |
| A6 | Profile › Sign out, sign in again | Same name, addresses and bookings come back |

### B. Home, services and prices

| ID | Steps | Expected |
|---|---|---|
| B1 | Open Home | Address line, car size, services with prices from the server, monthly plan, how it works |
| B2 | Change car size (hatchback → SUV) | Prices on Home and service pages change to the SUV prices |
| B3 | Change the address to one outside the service area | "Not covered" notice; booking is blocked there |
| B4 | Open each service from Home and from Services | Photo, what's included, duration, price for the chosen car |
| B5 | Admin changes a price in App Catalog & Rules, customer pulls to refresh | New price shows in the app |
| B6 | Turn mobile data off, open a screen | Friendly offline message with retry; works again when back online |

### C. Booking (the main journey)

| ID | Steps | Expected |
|---|---|---|
| C1 | Book a wash: service → Book → extras (if any) → pick a time → review → send | "Booking sent" screen with the ref; status **Requested** with "confirm within …" |
| C2 | Add extras (seat, roof) and a coupon on review | Bill from the server: extras, coupon discount, GST if any, "To pay after the service" |
| C3 | Use an invalid or expired coupon | Clear reason, booking still possible without it |
| C4 | Two testers pick the same slot at the same time | The second one gets "slot taken" with other times offered |
| C5 | Try a time outside 8 AM–6 PM or beyond the booking window | Not offered |
| C6 | Admin confirms the booking in the inbox | App shows **Confirmed**; Home shows the live booking card |
| C7 | Worker taps "On the way" | App shows **On the way** |
| C8 | Worker starts the job with a photo | App shows **In service** |
| C9 | Worker completes with UPI or cash | App shows **Completed**; the invoice opens and the amounts match the bill |
| C10 | Customer opens the invoice link from WhatsApp messages (staging log) | GST invoice PDF opens |

### D. Changes and problems

| ID | Steps | Expected |
|---|---|---|
| D1 | Cancel a **requested** booking | Cancelled at once, no fee |
| D2 | Cancel a confirmed booking more than 4 hours before | Sent as a request; no fee |
| D3 | Cancel a confirmed booking less than 2 hours before | Late-cancel fee of ₹100 is shown before confirming |
| D4 | Ask to change the time of a confirmed booking | Sent as a request; admin accepts or offers another time |
| D5 | Admin offers a new time (e.g. rain) | App asks the customer to accept or decline; both work |
| D6 | Worker marks "customer not available" | App shows the right status and note |
| D7 | Admin marks a booking as unable to serve (worker can't come) | App shows it with the team's note; customer can book again |
| D8 | Admin books on the phone for a customer | The booking shows in that customer's app |

### E. Plans, offers and account

| ID | Steps | Expected |
|---|---|---|
| E1 | Buy the monthly plan | Plan shows in Profile › Plans with washes left |
| E2 | Book a wash from the plan | Washes left goes down by one after it is completed; no charge for that wash |
| E3 | Offers tab | Coupons from the server; tap to copy or use |
| E4 | Wallet credit (admin adds credit) | Balance shows; it is used on the next bill |
| E5 | Referral | Code and share work |
| E6 | Add, edit and delete addresses | Works; an address used by an upcoming booking can't be deleted |
| E7 | Add or change the car | Saved; prices follow the new size |
| E8 | Help on WhatsApp | Opens WhatsApp with the support number |

### F. Phone behaviour

| ID | Steps | Expected |
|---|---|---|
| F1 | Android back on any tab other than Home | Goes to Home, does not close the app |
| F2 | Android back on Home | Closes the app |
| F3 | Back inside the booking flow | Goes to the previous step, nothing lost |
| F4 | Large text (Settings › Display › Font size max) | Nothing is cut off or overlapping |
| F5 | Leave the app for 30+ minutes, reopen | Data refreshes, still signed in |
| F6 | Slow network (2G/3G) | Loading states, no duplicate bookings from double taps |

## Exit criteria (ready for production)

- Every case in C and D passes on at least two different phones.
- No open S1 or S2 bugs.
- Admin and workers have run a full day of bookings on staging without help.
- All the S3 bugs are either fixed or written down as accepted.
