# Loan Plan · ប្រព័ន្ធឥណទាន

An Android-first Flutter/GetX loan origination and collections app for Cambodia.
It uses Supabase Auth, Postgres, Storage, and transactional RPCs. A fictional
portfolio is available on the local Supabase stack.

## What is included

- Khmer-first Material 3 UI using Kantumruy Pro, with an English switch.
- Officer and manager login/permissions; bottom navigation for Dashboard,
  Applications, Customers, and Collections.
- Customer registration with face capture and Google Maps pin; existing-customer
  selection; application draft/submission/review; separate disbursement.
- Daily, weekly, and monthly schedules; partial/full collections; idempotent
  receipt request IDs; status/late-day display.
- KHR-only origination, schedules, collections, and dashboard totals at a
  Cambodia report date, with repayment-frequency filtering.
- Khmer-compatible Kantumruy Pro PDF preview and sharing from saved schedules.
- Database migrations with constraints, indexes, RLS, scoped private Storage policies,
  audit records, transactional RPCs, and allocation-based reporting.
- Manager-only employee administration for creating staff, changing roles,
  activating/deactivating accounts, and safely removing unused accounts.
- Fictional demo data in Flutter and an optional database seed.

The exact financial rules are intentionally easy to find in
[`docs/repayment_rules.md`](docs/repayment_rules.md). The SQL implementation is
the authority; the Dart schedule engine is only its offline preview mirror.

## Flutter source structure

Flutter screens and their models are grouped under
[`lib/src/features`](lib/src/features) by feature. Each feature uses a
`pages/` folder for screens and a `models/` folder when it owns data types.
The folders are `auth`, `home`, `applications`, `customers`, `loans`,
`collections`, and `staff`. Dart files use `snake_case` and classes use
`PascalCase`, for example `applications/pages/application_form_page.dart`
contains `ApplicationFormPage`.

Shared routes, repositories, services, and widgets live in `lib/src`.
The files in `lib/src/models` remain aggregate imports for shared code.

## Supabase `.env` configuration

Copy [`.env.example`](.env.example) to `.env`, then set `SUPABASE_URL`,
`SUPABASE_PUBLISHABLE_KEY`, `APP_ENV`, and optionally `GOOGLE_MAPS_API_KEY`.
The `.env` file is loaded at application startup. Compile-time `--dart-define`
values take precedence over `.env` values.

Use `APP_ENV=local` only for an HTTP local Supabase endpoint. Production and
hosted development endpoints must use HTTPS.

## Run in Chrome with .env

Use Flutter 3.41+ and Chrome. From the project directory, run:

```powershell
flutter pub get
flutter run -d chrome
```

Sign in with a staff account from the Supabase project configured in `.env`.
For a release build, pass `.env` at build time so configuration is still
available on hosts that block requests for dotfiles.

```powershell
flutter build web --dart-define-from-file=.env
```

The browser can read bundled client settings. Use the Supabase publishable key
and an HTTP-referrer-restricted Maps key when Maps is configured.

## Run with a local Supabase database

Start Docker Desktop, then run these commands from the project folder in
PowerShell 7. The setup creates two local test staff accounts and seeds a
fictional KHR portfolio with customers, products, applications, loans,
installments, payments, allocations, and audit events. It includes a partial
payment, a settled loan, and applications ready for manager review. The
local test accounts use `demo1234` when first created.

```powershell
npx supabase start --exclude logflare,vector,imgproxy,realtime,supavisor,studio,postgres-meta
pwsh -File scripts/configure-local-database.ps1 -SeedDemo
flutter run -d chrome --dart-define-from-file=env/local.json
```

Use `officer@demo.kh` to create and submit applications. Use `manager@demo.kh`
to review, disburse, and create employees from **More > Employee management**.
Employee creation requires the local Edge Runtime. If the stack was started
without it, run `npx supabase functions serve` in a separate terminal.

To run the same database-backed app on an Android emulator, generate its
loopback configuration and run a debug build.

```powershell
pwsh -File scripts/configure-local-database.ps1 -AndroidEmulator
flutter run --dart-define-from-file=env/local-android.json
```

The local stack persists data across app restarts and `npx supabase stop`.
Use it for development and test data. For a deployed app, use a hosted HTTPS
project and provision real staff accounts separately.

## Hosted Supabase setup

The app contains no privileged key. A mobile app may contain only a Supabase
publishable key (or legacy anon key); never put a secret/service-role key in a
Dart define, source file, APK, or repository.

1. Create a Supabase project. Install Docker and Supabase CLI v3. The CLI is
   local-first, so hosted commands below explicitly use `--remote`.
2. Authenticate/link and apply the migration:

   ```powershell
   npx supabase@latest login
   npx supabase@latest link --project-ref YOUR_PROJECT_REF
   npx supabase@latest db push --remote --yes
   npx supabase@latest functions deploy manage-employee --remote=YOUR_PROJECT_REF --use-api --yes
   ```

3. In Dashboard > Authentication > Users, create staff accounts. For the
   optional seed, use `officer@demo.kh` and `manager@demo.kh`.
4. Add matching profiles in SQL Editor (replace the UUIDs with Auth user IDs):

   ```sql
   insert into public.staff_profiles (id, full_name, email, role)
   values
     ('OFFICER_AUTH_UUID', 'Vannak Officer', 'officer@example.kh', 'officer'),
     ('MANAGER_AUTH_UUID', 'Sophea Manager', 'manager@example.kh', 'manager');
   ```

   This manual step bootstraps the first manager. After that, the manager can
   create and administer employees from **More > Employee management**.
5. For fictional data in a hosted test project, run `supabase/seed.sql` in
   SQL Editor after applying the migrations and creating the two demo Auth
   users. Rerunning the seed skips existing fixtures.
6. Copy `env/dev.example.json` to `env/dev.json`, then fill in Project URL and
   the publishable key from Dashboard > Connect. `env/*.json` is ignored.

Active officers can access their assigned customers, applications, and loans.
Active managers can view the full portfolio and manage employees across the
workspace. Database RPCs enforce the staff role, record ownership, status,
currency precision, amounts, and duplicate disbursement/payment conditions.

If Data API automatic exposure is disabled, the migration's explicit grants
still cover `authenticated`, but `public` must remain in Dashboard > Integrations
> Data API > Exposed schemas. The private `customer-faces` bucket and its object
policies are created by the migration.

## Google Maps and Android

1. In Google Cloud, enable **Maps SDK for Android** and create an Android key.
2. Restrict it to package `com.loanplan.loan_plan` and the SHA-1 certificate for
   each signing environment. Get the debug SHA-1 with:

   ```powershell
   Set-Location android
   .\gradlew signingReport
   Set-Location ..
   ```

3. Set the key for the Android manifest and also pass it as a Dart define so the
   map picker knows it is enabled:

   ```powershell
   $env:GOOGLE_MAPS_API_KEY='YOUR_ANDROID_MAPS_KEY'
   flutter run --dart-define-from-file=env/dev.json
   ```

Without a key, the app deliberately falls back to manual latitude/longitude
entry. On the Android emulator, use a Google APIs image and set a location from
Extended Controls. Camera capture works best on a physical device; the emulator
can use its virtual camera.

## PDF fonts

Repayment PDFs follow the app's Khmer or English setting. The app bundles
Kantumruy Pro regular and bold under the [SIL Open Font License](assets/fonts/OFL-KantumruyPro.txt)
so PDF generation works offline. Flutter shapes the visible Khmer glyphs and
the PDF keeps a Unicode text layer for search and copy.

## Validation commands

```powershell
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test
flutter build apk --debug
```

For a local Supabase stack:

```powershell
npx supabase@latest start
npx supabase@latest test db
```

The pgTAP file checks required tables/functions, RLS flags, rounding, frequency
dates, and month-end behavior. Dart tests also cover exact principal rounding,
partial allocation, settled late days, idempotent retries, conflicting request
reuse, and manager-only approval. A live stack is still required to execute and
verify hosted RLS/Storage policies and RPC transactions.

## Environment notes

- Production should use a separate `env/prod.json` (also ignored) and a separate
  restricted Maps key.
- `supabase_flutter` is pinned by `pubspec.lock`. Upgrade deliberately and rerun
  analysis/tests; client major versions can change initialization and query APIs.
- The debug APK uses Flutter's generated debug signing config. Configure a
  protected release keystore before shipping.
"# loan_plan" 
