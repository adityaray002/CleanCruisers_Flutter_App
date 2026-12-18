# CleanCruisers app: design system rules

Rules for turning Figma designs into code in this repo. Read this before implementing any design from Figma (via the Figma MCP server or a screenshot).

**The one rule:** Figma output is a reference, not code to paste. This is a **Flutter** app. Figma MCP returns React/Tailwind-style output; translate it into Flutter widgets built from the tokens and components below. Never add hex colours, raw font sizes or one-off paddings when a token or widget already covers them.

---

## 1. Stack

| Concern | What's used |
|---|---|
| UI framework | Flutter (Material 3, `useMaterial3: true`), Dart SDK `>=3.3.0 <4.0.0` |
| State | `flutter_riverpod` 2.x (`Provider`, `StateNotifierProvider`, `StreamProvider`) in `lib/providers/app_providers.dart` |
| Navigation | `go_router` 14 in `lib/core/router.dart`. Tabs live in a `ShellRoute` (`MainShell`); everything else is a pushed route |
| Fonts | **Manrope**, one font family with five weights (400–800) declared in `pubspec.yaml` from `assets/google_fonts/`, so `copyWith(fontWeight: …)` works. `test/flutter_test_config.dart` loads it for tests |
| Backend | **ShineStaff** (the owner's booking and worker system) through the API in `docs/API_CONTRACT.md` (`lib/data/api/`). Firebase Auth is used only for the customer's phone OTP (`lib/data/auth_service.dart`). Test builds run an in-app fake server instead (see section 9) |
| Build | Flutter tooling only (no web bundler or CSS pipeline). `flutter build web --release` / Android / iOS |
| Styling | Plain Flutter widgets + `ThemeData`. No CSS, no styled-components, no Tailwind |

There is **no Storybook**. To look at a widget, render it with the screenshot tool (section 8).

---

## 2. Design tokens: `lib/core/theme.dart`

All tokens are static Dart constants. There is no token pipeline (no Style Dictionary, no JSON); edit `theme.dart` directly. When a Figma variable has no matching token, add it to the right class here; don't inline the value.

### Colours: `AppColors`

| Token | Hex | Use |
|---|---|---|
| `brand` | `#1DE874` | Logo green. **Accents on dark backgrounds only** (fails contrast on white) |
| `primary` | `#15803D` | Buttons, links, selected states, icons on light |
| `primaryDk` | `#166534` | Text on `primarySoft` |
| `primarySoft` | `#E8F7EE` | Tinted backgrounds, selected cards, info notices |
| `ink` | `#0B0F10` | Brand black: hero headers, dark cards, splash |
| `bg` | `#F5F6F8` | Scaffold background |
| `surface` | white | Cards, sheets, inputs |
| `surfaceAlt` | `#F0F2F5` | Disabled/secondary fills, segmented-control track |
| `border` | `#E3E6EA` | Card and input borders, dividers |
| `text` / `textMuted` / `textSubtle` | `#111827` / `#4B5563` / `#6B7280` | Primary / body / captions |
| `error`, `errorSoft` | `#DC2626`, `#FEF2F2` | Errors |
| `warning`, `warningSoft` | `#B45309`, `#FFF7E6` | Warnings, "needs attention" |
| `star` | `#F59E0B` | Ratings |

### Spacing: `AppSpace`
`xs 4 · sm 8 · md 12 · lg 16 · xl 20 · xxl 24 · section 32 · page 20` (`page` is the horizontal screen gutter). 8-point rhythm with 4-point half steps; snap Figma values to these.

### Radius: `AppRadius`
`sm 10 · thumb 12 (small photos in list rows) · md 14 (default card/input/button) · lg 20 (sheets, dialogs, big cards) · sheet 28 · pill 999`.

### Shadow: `AppShadow`
`card` (soft two-layer, cards) and `raised` (upward, bottom bars).

### Typography: `AppText` (Manrope)

| Style | Size / line / weight | Use |
|---|---|---|
| `hero` | 32 / 38 / 800 | The Home hero headline only: the strongest text in the app (not text-scaled, fixed two lines, shrinks to fit narrow phones) |
| `display` | 30 / 36 / 800 | Big headings: dark status cards, sign-in hero, splash |
| `h1` | 24 / 30 / 800 | Screen headings |
| `h2` | 20 / 26 / 800 | Section headings, sheet titles |
| `h3` | 16 / 22 / 700 | Card titles, step headings |
| `title` | 16 / 600 | Titles of compact cards and tiles |
| `body`, `bodyStrong` | 14 / 20 / 400, 600 | Body text, emphasised values |
| `small`, `smallStrong` | 13 / 400, 600 | Secondary text, service descriptions |
| `caption` | 12 / 600 | Small labels |
| `overline` | 12 / 600, tracking 1.0 | ALL-CAPS labels |
| `price` | 22 / 28 / 800 | Prices (bottom bars, bills) |
| `priceSm` | 18 / 800 | Prices inside dense rows and tiles |
| `button` | 16 / 700 white | Set by the button themes. Kept at 16 on purpose: these are the conversion CTAs |
| `nav` | 12 / 16 / 600 | Bottom navigation labels (set by the theme) |

Use `AppText.x.copyWith(color: …)` to recolour. Don't build new `TextStyle`s from scratch, and don't override `fontSize`: pick the scale step instead (the only exceptions are long-form blog text and `PriceText(size:)`). Avoid stacking bold: one bold element per card is usually enough. Headings above card level are 800; card titles stay 700 so a list of cards doesn't shout.

```dart
Text('Your car', style: AppText.h2),
Text('Takes about 2 hrs', style: AppText.small.copyWith(color: AppColors.primaryDk)),
```

### Theme
`AppTheme.light` wires the tokens into Material: buttons (54 px tall, `md` radius), inputs (filled white, `border` outline, `primary` focus), app bar (flat, `bg`), navigation bar, snackbars (floating, dark), bottom sheets and dialogs (`lg` radius). Prefer themed Material widgets (`ElevatedButton`, `TextField`, `AlertDialog`) over restyling them per screen. Status-bar styles: `AppTheme.overlayDark`; use a light variant over dark heroes.

---

## 3. Component library

Shared widgets live in `lib/widgets/`. Screen-private widgets are `_Private` classes at the bottom of their screen file. **Reuse before creating.** Promote a private widget to `lib/widgets/` once a second screen needs it.

### `lib/widgets/ui.dart`: primitives

| Widget | Signature | Figma equivalent |
|---|---|---|
| `PrimaryButton` | `(label:, onPressed:, icon?, loading, expand=true, dense)` | Filled green CTA (haptic + spinner built in) |
| `SecondaryButton` | `(label:, onPressed:, icon?, expand, dense)` | Outlined button |
| `AppCard` | `(child:, padding=16, onTap?, selected, color?, radius=md)` | Any white card; `selected` = green border + tint |
| `SectionHeader` | `(title, subtitle?, actionLabel?, onAction?)` | Section title + "See all" |
| `Pill` | `(label, icon?, tone: PillTone.neutral/brand/solid/dark/warning)` | Tag / badge / status chip. The only pill shape: `solid` (filled green) for highlights, `neutral` for facts. Long labels wrap; in a `Row`, wrap it in `Expanded`/`Flexible` |
| `CheckItem` | `(text, included=true)` | ✓ / ✕ list row |
| `InfoRow` | `(icon:, label:, value:, trailing?, onTap?)` | Icon + label + value list row |
| `IconBadge` | `(icon, size=40, dark=false)` | Icon in a tinted rounded square |
| `PriceText` | `(amount, from=false, suffix='', size)` | ₹ price with "Starts at" |
| `NoticeBox` | `(icon:, text:, warning=false)` | Inline info / warning banner |
| `BottomActionBar` | `(child:, top?)` | Sticky bottom bar (price + CTA); `top` = pinned summary above the button |
| `EmptyState` | `(icon:, title:, message:, action?)` | Empty / error placeholder |
| `showMessage(context, text, action?)` | function | Snackbar / toast |

### Feature widgets

| File | Widgets |
|---|---|
| `lib/widgets/service_widgets.dart` | `ServiceImage` (photo or branded tile), `ServiceCard` (home carousel card), `ServiceRow` (list row, exact price if `car:` given), `BrandMark`, `CornerBrandMark` |
| `lib/widgets/booking_progress.dart` | `BookingProgress(status:, showLabels)` stepper; `progressIndex()`, `headlineOf(Booking)`, `chipOf(BookingState)` → `(label, PillTone)`, the one place booking status words come from |
| `lib/widgets/motion.dart` | `Reveal` (fade/slide in on scroll), `KenBurns` (slow photo zoom), `PressScale` (tap shrink), `ConfettiBurst` |
| `lib/widgets/contact_actions.dart` | `openWhatsApp()` (general support only, never booking data), `openLink()`. No phone-call buttons anywhere in the app |
| `lib/widgets/customer_sheets.dart` | `AddressForm`, `showAddressSheet()` ("Where's your car?": current location, saved addresses as radio cards, blocks not-covered ones, links to `/addresses`), `showAddressForm(existing?)`, `showCarSheet()`, `addressCoverage(ref, address)` (server coverage, area-name fallback), `CoverageChip` |
| `lib/widgets/offer_card.dart` | `OfferCard.public` (coupon ticket) for an offer from the server (`publicOffersProvider`) |
| `lib/widgets/brand_header.dart` | `BrandWithAddress` (logo + wordmark + where the car is), `ParkedAtLine(withOverline)` ("Home · address ⌄", opens the address sheet), `CarPill` (car size, opens the car sheet), `RoundSurface` (bordered pill/circle for header controls) |
| `lib/screens/auth/login_screen.dart` | `CarTypePicker` (radio list: size, example models, optional price), reused by sign-up and the car sheet |
| `lib/screens/location/` | Sign-up location (Snabbit-style): `MapPinScreen` (`/login/address`: the map first, at the phone's location; fixed pin with the place name, full address, area check, "zoom in" before Confirm) → `SelectLocationScreen` (`/login/search`, opened from the map's search pill; returns the picked place) → `CompleteDetailsScreen` (`/login/details`: flat/floor, building, area, parking, Save as) → Home. Adding another address later ("Add a new address" in the address sheet or on `/addresses`) opens the same screens at `/address/new` (`adding: true`: no skip, a new entry named by the first free label, then back to where it started); editing a saved one still uses `showAddressForm`. An address without a flat (restored from the server) is asked for it once before booking (`_ParkingDetails` in the booking flow). Services in `lib/data/location/location_services.dart` (Places over HTTPS, phone geocoder, GPS), swapped in tests through providers |
| `lib/screens/addresses_screen.dart` | `AddressesScreen` (`/addresses`); `AddressesScreen.bookingUsing()` blocks deleting an address an upcoming booking uses |

### Patterns to follow

```dart
// Card with icon row, the most common block in the app
AppCard(
  onTap: () => context.push('/service/${s.id}'),
  child: Row(children: [
    const IconBadge(Icons.local_car_wash_rounded),
    const SizedBox(width: AppSpace.md),
    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(s.name, style: AppText.bodyStrong),
      Text(s.tagline, style: AppText.small),
    ])),
    const Icon(Icons.chevron_right_rounded, color: AppColors.textSubtle),
  ]),
);

// Screen with sticky CTA
Scaffold(
  body: ListView(padding: const EdgeInsets.fromLTRB(AppSpace.page, 8, AppSpace.page, 32), children: [...]),
  bottomNavigationBar: BottomActionBar(
    child: PrimaryButton(label: 'Continue', onPressed: next),
  ),
);
```

- Every tappable custom widget gets `Semantics(button: true, label: …)`; text fields get a `Semantics(label:, textField: true)` with the visible label.
- Selected state = `AppColors.primary` border/fill + `primarySoft` tint (see `CarTypePicker`, `_TimeChip`). Chips that pick one of a few (day, address label, need) are dark (`ink`) when selected.
- Light haptics on selection: `HapticFeedback.selectionClick()`.

### Business truths the screens must keep

- Payment is after the service (cash/UPI). Bills say "To pay after the service".
- A slot is a **request**; the team confirms it on WhatsApp, "usually within 1–2 hours" in working hours (8 AM – 6 PM). The server's `confirmBy` / `statusNote` say when. Cancelling a confirmed booking and changing the time are requests too, never instant.
- **The server decides everything with money or time in it**: start times, prices, the bill (coupons, credit, automatic offers, GST), fees, plans. The app only shows them; never compute a price or a rule on the phone.
- When a start time is taken while sending, the server answers `SLOT_TAKEN` with alternatives and the flow offers them.
- Workers can't reject jobs; customers never see a worker's name, phone or location.
- No ratings, reviews or expert names until they are real data (`kRatingValue` is null).

---

## 4. Icons

- **Material Icons only** (`Icons.*`, built into Flutter, tree-shaken in release). Prefer the `_rounded` variants for filled glyphs and `_outlined` for line icons, matching neighbouring screens.
- No custom SVG icon set, and no `flutter_svg`. If a Figma icon has no Material match, pick the closest Material icon; only add an SVG/icon font after checking with the owner.
- Sizes in use: 18–20 inline, 22–28 in tiles, 40–46 icon containers (`IconBadge`).
- Icon colour: `AppColors.primary` on light, `Colors.white` / `AppColors.brand` on `ink`, `textSubtle` for chevrons and hints.

---

## 5. Assets

| What | Where | How |
|---|---|---|
| Photos | `assets/images/*.jpg` (~3.5 MB total, pre-compressed JPEGs) | `Image.asset('assets/images/wash_collage.jpg', fit: BoxFit.cover)`, or through `ServiceImage` |
| Logo | `assets/images/logo.png` | Also the launcher-icon source (`flutter_launcher_icons`) |
| Fonts | `assets/google_fonts/Manrope-*.ttf` (Regular, Medium, SemiBold, Bold, ExtraBold) | Declared in `pubspec.yaml` as the `Manrope` family; a new weight needs a new entry there |
| Splash source art | `design/splash/` (not bundled) | Regenerate: `dart run flutter_native_splash:create` |
| Web icons | `web/icons/`, `web/favicon.png` | |

- `pubspec.yaml` registers the folders (`assets/images/`, `assets/google_fonts/`). New files dropped there are picked up without editing the pubspec.
- Name files `snake_case` by content (`card_wash_full.jpg`, `seat_shampoo.jpg`). The `card_*` files are home-card crops.
- Photos showing the team's logo are listed in `_brandedPhotos` (`lib/models/service.dart`); others get a `CornerBrandMark` overlay automatically.
- No CDN and no network images. Everything ships in the app. Export Figma images as JPEG (photos) or PNG (transparency), sized for ~3× phone width at most, compressed.

---

## 6. Styling and layout

- **No global stylesheet.** "Global styles" = `AppTheme.light` plus the tokens. Per-widget styling is via constructor params and `copyWith`.
- **Mobile-first, portrait-locked** (`main.dart`). Layouts target 360–430 px wide.
- **Text scaling:** user scale is respected but clamped to 1.3× app-wide (`main.dart`); Home clamps further to 1.15× (`MediaQuery.withClampedTextScaling` in `home_screen.dart`). Never use fixed heights or `childAspectRatio` grids for text-bearing tiles; size by content (`Wrap` + `LayoutBuilder` widths, as in `_QuickServices`). `test/layout_test.dart` fails on any overflow at 1.0× and 1.3×.
- **Responsive:** little is needed; use `LayoutBuilder` for column widths and `ConstrainedBox(maxWidth: 420–460)` on desk/web-style forms (ops screens, dialogs).
- **Important information must not hide below the fold.** Put the current selection or summary in `BottomActionBar(top: …)` (e.g. the slot summary in the booking flow).
- **Customer-facing copy:** plain language. Say "slot" and "expert arrives between 9:30 – 10:30 AM", never "arrival window", "route" or "capacity". Times via `clockLabel()` / `timeRangeLabel()` (`lib/core/scheduling.dart`), money via `rupees()`, phones via `phoneLabel()`, days via `friendlyDate()` / `addDays()` (`lib/core/format.dart`). Never do date maths with `Duration(days:)`.

---

## 7. Project structure

```
lib/
  main.dart                 app entry, theme, text-scale clamp, Firebase init, live catalog prices
  firebase_options.dart     Firebase config from --dart-define (no keys in repo)
  core/
    theme.dart              ← design tokens + ThemeData
    router.dart             routes + OTP login gate (authRedirect)
    format.dart             rupees, dates, phone formatting
    pricing.dart            bundled price tables (fallback until the server catalog loads), car types
    scheduling.dart         customer time labels (clockLabel, timeRangeLabel)
    constants.dart          phone, WhatsApp, links
  data/
    api/                    the server API: models.dart (contract shapes), api.dart (interface),
                            http_api.dart (ShineStaff, to build), fake/ (test-build server + its rules),
                            address_convert.dart (address line ↔ server address)
    auth_service.dart       phone OTP login: Firebase, or the fake (OTP 123456) in test builds
    business_info.dart      business facts shown to customers (hours, city, areas)
    blog_data.dart
  models/                   booking.dart (profile, address line, request ref), service.dart (catalog), address.dart, blog_post.dart
  providers/                api_providers.dart (api, auth, config, catalog, offers, me, coverage),
                            booking_providers.dart (draft, availability, quote, bookings, plans, AutoRefresh),
                            app_providers.dart (profile, saved addresses, picked offer)
  widgets/                  ← shared components (section 3)
  screens/
    auth/                   login, OTP, name, address
    booking/                3-step booking flow: Extras (skipped when none) → Pick a time → Review (booking_flow_screen + booking_steps); also plan purchase and plan visits
    home, services, service_detail, bookings, booking_detail, booking_sent, profile, wallet (Offers), referral, plans, addresses, blog, splash
    test_tools_screen.dart  test builds only: act as the admin and worker
test/
  *_test.dart               unit, behaviour and layout tests (run with `flutter test`)
  fixtures.dart             shared customer/booking data for tests and screenshots
  screenshots/              visual review tool (not part of the normal test run)
docs/                       setup and business docs
```

Feature pattern: a screen file owns its layout and private sub-widgets; data comes from Riverpod providers; business rules live in `core/` or `models/` as pure Dart so they can be tested.

---

## 8. Figma → code workflow for this repo

1. Get the design (`get_design_context` / `get_screenshot`) and map every colour, text style, radius and spacing to the tokens in section 2.
2. Map each Figma component to an existing widget (section 3). Only create a new widget if nothing fits. Put it in `lib/widgets/` if it's shared, otherwise as a `_Private` class in the screen file.
3. Icons → closest `Icons.*` (section 4). Images → `assets/images/` (section 5).
4. Write customer copy in plain language (section 6).
5. Verify:
   - `flutter analyze` (must be clean)
   - `flutter test` (layout tests catch overflow at 130 % text)
   - Visual check: `flutter test test/screenshots/screens_dev.dart --dart-define=ONLY=home,flow3`, with `SHOTS_DIR` set to an output folder. It writes `<name>_fold.png` (what a phone shows without scrolling) and `<name>_full.png` with real fonts. Compare them against the Figma frame. Add `--dart-define=WIDTH=360 --dart-define=TEXT_SCALE=1.15` to check a small phone with large text.

---

## 9. Server, test builds and the fake server

- All booking data comes from the server through `CleanCruisersApi` (`lib/data/api/api.dart`), following `docs/API_CONTRACT.md`. The business rules and the customer-to-admin parity are in `docs/SHINESTAFF_ADMIN_PARITY.md`.
- **Test build:** `flutter run --dart-define=FAKE_SERVER=true`. Login takes any 10-digit number with OTP **123456**; an in-app fake server (`lib/data/api/fake/`) answers like ShineStaff and saves its state on the phone. Profile → **Test tools** acts as the admin and worker (confirm, on the way, complete, rain, car is an SUV…). Profile → reset test data starts over.
- **Real server:** `--dart-define=API_BASE_URL=https://<shinestaff-host>/api/app/v1`. `HttpApi` (`lib/data/api/http_api.dart`) sends the Firebase ID token, refreshes it once on `AUTH_REQUIRED`, maps errors to `ApiException`, and reads the server's IST timestamps (`+05:30`) as IST wall-clock times, the same as the fake server.
- **Maps:** put `MAPS_API_KEY` in `dart_defines/firebase.json` (not committed). Gradle reads it for the Android map; the app uses it for Places search. Without it the app still works: no map tiles (a plain stand-in) and no search, GPS and pincode only. Google map loads on Android are free; Places search has a monthly free cap.
- **Real server without Firebase (testing only):** add `--dart-define=DEV_LOGIN=true`. Any number, OTP **123456**, token `dev:<phone>`. ShineStaff accepts it only on a staging server (`APP_AUTH_DEV=true` and `APP_ENV=staging`; see ShineStaff docs/STAGING.md), never on the live one. Test tools stay hidden (they need the fake server).
- Name, car and addresses go to the server when they are saved; addresses the server didn't get are sent again when Home opens.
- `test/http_api_test.dart` checks `HttpApi` against a fake HTTP server. `test/http_api_e2e_test.dart` runs a whole booking against a real local ShineStaff (throw-away database only): `flutter test test/http_api_e2e_test.dart --dart-define=E2E_API=http://localhost:5000 --dart-define=E2E_ADMIN_PHONE=… --dart-define=E2E_ADMIN_PASSWORD=…`. It is skipped without `E2E_API`.
- `test/fake_api_test.dart` lists the server rules (capacity, holds, money, fees, plans…). ShineStaff must pass the same cases.
- Booking screens refresh every 30 s while open (`AutoRefresh` in `booking_providers.dart`) and on pull.
- Tests that need data use `fixtureApi()`, `fixtureBooking(api, Fx.…)` and `fakeOverrides(api)` from `test/fixtures.dart`.
