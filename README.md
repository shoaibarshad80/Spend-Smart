# SpendSmart

![Language](https://img.shields.io/badge/Flutter-02569B?logo=flutter&logoColor=white) ![Platform](https://img.shields.io/badge/platform-Mobile_·_Android_&_iOS-24292F?logo=project&logoColor=white) [![Live Demo](https://img.shields.io/badge/Live_Demo-visit-2EA44F?logo=vercel&logoColor=white)](https://shoaibarshad80.github.io/Spend-Smart/) ![Stars](https://img.shields.io/github/stars/shoaibarshad80/Spend-Smart?style=social) ![Last%20Commit](https://img.shields.io/github/last-commit/shoaibarshad80/Spend-Smart/main?label=last%20commit)

A premium student expense-tracking Flutter app — **frontend only**. All data is local sample data managed with Provider. Built as a Mobile Application Development university project.

**Live demo:** [shoaibarshad80.github.io/Spend-Smart](https://shoaibarshad80.github.io/Spend-Smart/) — deployed automatically to GitHub Pages on every push to `main`.

> Preview-ready. The whole repository can be downloaded as a ZIP, opened in any IDE with Flutter installed, and run with `flutter pub get && flutter run`.

---

## Features

- **Onboarding + Auth (5 screens)** — splash, 3-page onboarding, login, register, forgot password. All local; no real auth.
- **Dashboard** — greeting row, monthly budget hero card with animated progress, quick-action tiles (Scan, Voice, Insights, Goals, Income, Lend), 7-day spending chart, top categories, recent transactions.
- **Income Manager (2 tabs)** — Job Income planner that calibrates the monthly budget from a fixed salary, plus Other Earnings for ad-hoc income entries.
- **Lend & Borrow** — friend-to-friend money ledger: gave / took / net summary, outstanding vs settled tabs, settle + delete actions, add-entry sheet.
- **SplitSmart Bill** — split bills & tips with friends, shareable bill summary.
- **Expenses (6 screens)** — add expense, transactions list with search + filter chips, expense details, edit, category selection grid.
- **Voice Entry (real)** — speech recognition via `speech_to_text` (Web Speech API on web, native engine on Android/iOS). The transcript is parsed into amount + category + title and always shown for confirmation before the expense form opens.
- **Bill Scan (real OCR)** — live camera scan, take photo, or gallery pick; OCR runs through a platform-adaptive engine (Google ML Kit on mobile, Tesseract.js on web) and returns ranked amount candidates — the user picks one (or types an amount) and reviews merchant/category before saving, so a misread bill can never record a wrong expense.
- **Budgets (2 screens)** — overview with per-category mini bars, edit budget.
- **Analytics** — Daily / Weekly / Monthly segmented filter, donut chart, monthly bar chart, average daily spend, highest spending day.
- **Goals (4 screens)** — savings goals list, create, details with hero animation + completion state, add money with quick chips.
- **Smart Advice** — 3–4 suggestion cards derived from real provider data (top category, transport tip, pacing, savings boost).
- **Notifications** — list with type icons, tap-to-read, Mark All Read.
- **Profile + Settings (6 screens)** — profile with spending/savings stats, edit profile, general settings, notification toggles, currency selection, theme settings.
- **Responsive web layout** — on desktop the whole app is framed in a centered phone-width column; phones use the full viewport.
- **Floating bottom nav** with central gradient FAB. IndexedStack preserves tab state.
- **Light + Dark themes** with full styling; theme persists across restarts.
- **Currency switching** (PKR / USD / EUR / GBP) — display-only formatting change.
- **Charts read from providers** — add/edit/delete expense instantly updates dashboard, transactions, analytics, and budget progress.

Total: **35+ screens** following the spec exactly.

---

## Tech Stack

- Flutter stable (>=3.24.0), Dart (>=3.4.0)
- Material 3 with custom light + dark ThemeData
- `google_fonts` — Plus Jakarta Sans (fetched at runtime; falls back to Material default if offline)
- `provider` — state management
- `fl_chart` — donut + bar + line charts
- `shared_preferences` — theme preference, first-launch flag, notification prefs, currency
- `intl` — currency + date formatting
- `supabase_flutter` (>=2.18.3) — optional cloud backend, see the **Supabase** section below
- `speech_to_text` (>=7.5.0) — real voice entry (web + mobile speech recognizers)
- `camera` (>=0.12.2) — in-app live camera preview for bill scanning
- `google_mlkit_text_recognition` (>=1.0.3) — on-device OCR on Android/iOS (web uses Tesseract.js from CDN, see `web/index.html`)

Only allowed packages are used; no extra dependencies that break web/emulator preview.

---

## Folder Structure

```
Spend-Smart/                # repository root
├── pubspec.yaml
├── analysis_options.yaml
├── README.md
├── web/                       # Flutter web entry (index.html + icons)
├── assets/
│   ├── images/.gitkeep        # Placeholder for future image assets
│   └── fonts/                 # Empty — fonts fetched via google_fonts
├── test/
│   └── app_test.dart
├── supabase/
│   └── schema.sql             # run once in the Supabase SQL Editor
└── lib/
    ├── main.dart              # Entry point + providers wiring
    ├── app.dart               # MaterialApp root
    ├── core/
    │   ├── theme/              # app_colors, app_theme, app_gradients, text_styles
    │   ├── constants/         # app_constants, app_strings
    │   ├── config/             # supabase_config — Supabase URL + anon key slots
    │   ├── services/           # supabase_service — one-time client init
    │   ├── utils/             # formatters, validators
    │   └── widgets/           # primary_button, glass_card, app_text_field,
    │                          # category_chip, progress_bar, stat_card,
    │                          # section_header, floating_nav_bar,
    │                          # empty_state, confirm_dialog, loading_shimmer
    ├── models/                # expense, category, budget, goal,
    │                          # app_notification, user_profile
    ├── data/sample_data.dart  # ← ALL DEMO DATA LIVES HERE
    ├── data/repositories/     # Supabase repositories (one per data module)
    ├── providers/             # expense, budget, goal, theme, notification,
    │                          # currency, notif_prefs, user
    └── screens/
        ├── splash/            # splash_screen
        ├── onboarding/        # onboarding_screen
        ├── auth/              # login, register, forgot_password
        ├── dashboard/         # main_shell, home_screen, spending_line_chart
        ├── expenses/          # add_expense, voice_entry, transactions,
        │                      # expense_details, edit_expense, category_selection
        ├── budgets/           # budget_overview, edit_budget
        ├── analytics/         # analytics_screen (donut + bar)
        ├── goals/             # savings_goals, create_goal, goal_details, add_money
        ├── advice/            # smart_advice_screen
        ├── notifications/     # notifications_screen
        ├── profile/           # profile_screen, edit_profile_screen
        └── settings/          # general_settings, notification_preferences,
                               # currency_selection, theme_settings
```

---

## How to Run

1. Make sure Flutter is installed (`flutter --version`). Stable channel ≥ 3.24 recommended.
2. From the project root:
   ```bash
   flutter pub get
   flutter run                 # Choose Chrome / Android / iOS / Web
   ```
3. For release web build:
   ```bash
   flutter build web
   ```
4. The first launch shows the splash → onboarding (first run only) → dashboard. Subsequent launches skip onboarding automatically (the flag is stored in SharedPreferences).

---

## Supabase (optional cloud backend)

The app ships Supabase-ready: while no credentials are set it runs exactly as before on local sample data; once configured, accounts are real Supabase Auth accounts (email + password, or **Continue with Google**) and every data module mirrors its records to your Supabase project — each account seeing only its own rows.

**No keys in the repo:** the project URL and publishable key are never committed. They are injected at build time with `--dart-define` locally and read from GitHub Actions secrets in the Pages build.

### 1. Create the tables (secure per-user schema)

Run `supabase/schema.sql` once in the Supabase SQL Editor (Dashboard → SQL Editor → New query → paste → Run). It creates:

`profiles` · `expenses` · `budgets` · `goals` · `income_entries` · `ledger_entries` · `notifications`

Every table has a `user_id uuid` column defaulted to `auth.uid()` and Row Level Security policies pinning each row to its owner — there are **no demo/anon policies**: without a signed-in user the tables are invisible even to someone holding the publishable key. The schema is re-runnable and ends with a checklist for enabling Google sign-in.

### 2. Add your project credentials (without committing them)

`lib/core/config/supabase_config.dart` reads two build-time defines and keeps `YOUR_…` placeholders as defaults:

```bash
flutter run \
  --dart-define=SUPABASE_URL=https://uskiinirktgnwpjwsxnd.supabase.co \
  --dart-define=SUPABASE_ANON_KEY=sb_publishable_...   # ← publishable (or anon) key
```

For the GitHub Pages build, set the same two values as **repo secrets** (Settings → Secrets and variables → Actions → New repository secret): `SUPABASE_URL` and `SUPABASE_ANON_KEY`. `.github/workflows/deploy.yml` passes them to `flutter build web` automatically.

### 3. Continue with Google

The login and register screens already contain the button — it calls `signInWithOAuth(OAuthProvider.google)`. One-time setup (checklist also at the bottom of `schema.sql`):

1. **Google Cloud Console** — OAuth consent screen → External; then Credentials → OAuth client ID → *Web application* with redirect URI `https://uskiinirktgnwpjwsxnd.supabase.co/auth/v1/callback`. Copy the client ID + secret.
2. **Supabase → Authentication → Sign In / Providers → Google** — enable and paste the client ID + secret.
3. **Supabase → Authentication → URL Configuration → Site URL** — set it to `https://shoaibarshad80.github.io/Spend-Smart/`. ⚠️ New projects default to `http://localhost:3000` — if this is left untouched, Google sign-in completes but the browser is bounced back to localhost ("This site can't be reached — localhost refused to connect").
4. **Supabase → Authentication → URL Configuration → Redirect URLs** — add `https://shoaibarshad80.github.io/Spend-Smart/**` (web) and `io.supabase.spendsmart://login-callback` (Android deep link, intent filter already in `AndroidManifest.xml`). Running the app locally? Also add `http://localhost:3000/**` (or the exact port `flutter run` prints) so the OAuth return is honored while testing.

Email + password auth works immediately after step 1 of the schema — no extra provider setup.

**Recommended — turn off email confirmation:** Supabase → Authentication → Sign In / Providers → Email → switch **"Confirm email"** off. The free plan's built-in email service sends only a couple of messages per hour, so with confirmation ON, repeated sign-ups exhaust the quota and fail with "email rate limit exceeded" (shown in the app as "Email limit reached…"). With it off, email/password sign-up returns a session instantly and no email is sent at all.

### 4. Behaviour once configured

- **Sign in first** — email/password accounts are created on the Register screen; Google accounts log in with one tap. The session email/name comes from Supabase and is mirrored locally so the splash gate works unchanged.
- **Per-user data** — after sign-in every provider reloads its lists and mirrors writes with the user's id; Row Level Security guarantees isolation server-side.
- **Google profile details and photos** — Continue with Google fills a blank profile name and email from the authenticated Google account. Users can choose or take a photo from Edit Profile; the image is uploaded to their owner-scoped path in the public `avatars` Storage bucket, and its URL is saved to `profiles.avatar_url`.
- **Live mirror** — every add / edit / delete / settle / mark-read is written to the matching table fire-and-forget, so the UI never waits on the network.
- **Offline safety net** — if the backend is unreachable when a write happens, the operation is remembered by `SyncQueue` (`lib/core/services/sync_queue.dart`) and replayed automatically — oldest first — as soon as Supabase answers again. The queue survives app restarts, de-duplicates newer edits of the same row and gives up on a poisoned write after 5 attempts so it can never block newer ones.
- **Multi-device live sync** — after start-up the app listens to Postgres changes on every mirrored table (`SupabaseService.tableChanges`); a change made on another device shows up on the affected screen within about a second (bursts are coalesced into a single debounced reload).
- **Never crashes** — if Supabase is not configured or unreachable the app stays in full local mode (all repository calls are no-ops with try/catch).

### 5. Notes

- New dependency beyond the original spec list: `supabase_flutter` (added to `pubspec.yaml`).
- Theme, currency, language and notification toggles stay device-local (SharedPreferences) by design — only user data is synced.
- `main()` is now async and awaits `SupabaseService.instance.init()` before `runApp`.
- The old demo-mode schema (anon read/write) was replaced by the per-user schema above. Accounts created locally in demo mode do not transfer — sign up again once Supabase is configured.
- "Continue with Apple" stays a demo placeholder: Supabase's Apple provider needs a paid Apple Developer account.

---

## App Configuration (no mock data)

The app ships with **zero mock data**: expenses, savings goals, notifications, lend & borrow entries, income earnings, the user profile and the budget limit all start **empty** (or 0). Every screen already shows its empty state until the real user creates data — locally or through the Supabase cloud sync.

**First-run flow:** the user registers first → the tutorial slides run → the setup screen asks for the **monthly income and savings/budget** → the dashboard. Nothing else is pre-filled.

The only thing left in `lib/data/sample_data.dart` is app *configuration* the UI needs to tag records:

- **Categories** — edit `SampleData.categories` (id, name, icon, color). Each `Expense.categoryId` references these IDs. Keep the IDs stable — records link to them.

> Tip: keep the IDs stable across rebuilds — `Expense.categoryId` and `Goal.id` are how records are linked together.

To change the default currency / theme / notification toggles, edit the SharedPreferences defaults in:
- `lib/providers/currency_provider.dart` (default `'PKR'`)
- `lib/providers/theme_provider.dart` (default `ThemeModeChoice.system`)
- `lib/providers/notif_prefs_provider.dart` (all default to `true`)

---

## Self-Check Report

- `flutter analyze` — **PASS** (0 errors, 0 warnings)
- `flutter build web` — **PASS** (compiles end-to-end)
- `flutter test` — **PASS**
- All 30 screens exist and are reachable via navigation
- Light and dark themes both fully styled
- Charts and dashboard read from providers, zero hardcoded money values in widgets
- Add/edit/delete expense updates dashboard, transactions, analytics instantly
- Add Money updates goal progress bars
- Search + filters + analytics period filters work
- Theme choice persists after restart; first-launch flag works
- Central FAB opens Add Expense; bottom nav never overlaps content

---

⭐ **Found this project useful? Give it a star — it really helps!**

Connect: [GitHub](https://github.com/shoaibarshad80) · [Portfolio](https://shoaibarshad-seven.vercel.app) · [LinkedIn](https://linkedin.com/in/shoaib-arshad-24200339b)
