# Schedule Calendar

A full-stack schedule, task, and part-time income management application built with **Flutter (Dart)** and **Spring Boot (Java)**. The app uses Schedule Calendar branding with selectable launcher icons on iOS and Android; web/PWA icons remain static.

🔗 **Live Web App:** [https://starwars-k.github.io/ScheduleCalendar/](https://starwars-k.github.io/ScheduleCalendar/)  
*(Note: The backend runs on Render's free tier, so the first request after inactivity may take 30–50 seconds to wake up.)*

🧪 **Interactive Trial Demo (No Login Required):** [https://starwars-k.github.io/ScheduleCalendar/?trial=true](https://starwars-k.github.io/ScheduleCalendar/?trial=true)  
*(Runs a 20-minute client-side sandbox preloaded with sample shifts, payroll targets, and to-dos—no account creation or backend cold-start wait required. `?mode=trial` is also supported.)*

📋 **Project Progress:** [PROGRESS.md](PROGRESS.md)

---

## Tech Stack

* **Frontend:** [Flutter](https://flutter.dev/) (Dart) – Web & Cross-Platform UI using `table_calendar`, `shared_preferences`, `http`, and `intl` (Deployed on GitHub Pages)
* **Backend:** [Spring Boot](https://spring.io/projects/spring-boot) (Java 17) – REST API, Business Logic & Token Authentication (Deployed on Render at `https://calendar-backend-qhny.onrender.com`)
* **Database:** [PostgreSQL](https://www.postgresql.org/) – Serverless Cloud Database on [Neon](https://neon.tech/) *(migrated from H2/MySQL)*
* **External Integrations & Monitoring:** [Nager.Date Public Holiday API](https://date.nager.at/), [Resend](https://resend.com/) (optional password reset emails), and [UptimeRobot](https://uptimerobot.com/) (`/api/health` availability monitoring)

---

## Key Features

### Multi-Timezone Calendar & Recurring Events
* **Apple Calendar Views:** Browse Month and continuous Year views covering 1920–2100, and open the daily timeline from Event Details. The year view shows twelve Sunday–Saturday mini-months in a 3 × 4 grid without weekday headers; the current month and today are highlighted in red. Selecting a calendar date updates the selected-day agenda without opening the timeline, and the month grid retains a fixed height while scrolling into the agenda. Tapping a year-view mini-month returns to Month View, and tapping the Calendar tab returns to today.
* **Consistent Tab Headers:** Main tabs display the `Schedule Calendar` app header; To-Do List, Payroll, and Settings show their page title without a username above it.
* **Calendar Header:** Month View shows the year control, month title and previous/next arrows, Search, and Add on one row. The Month/Day view-switch buttons have been removed; the daily Timeline View is opened only through the embedded timeline preview card on Event Details. Year View keeps only the app header.
* **Calendar Search & Feedback:** Search filters events by title or event type. Selecting a date updates the month agenda without opening the daily timeline; deleting an event displays a confirmation toast, and the initial Welcome event uses the user's selected timezone.
* **Timezone-Aware Scheduling:** Set independent start and end timezones per event; timestamps are normalized to UTC in PostgreSQL and rendered in the user's configured timezone.
* **Recurring Series Management:** Supports `Daily`, `Weekly`, `Biweekly`, `Monthly`, `Yearly`, and custom interval repeats for daily, weekly, monthly, and yearly schedules. Custom repeats can select weekdays, yearly months, monthly days of the month, or an nth weekday; yearly month and monthly day selections use Apple-style multi-select sheets. Repeat settings are editable when creating or editing an event and read-only in Event Details. Optional repeat end dates, single-occurrence edits, and bulk future deletion are supported.
* **Daily Timeline:** Open the 24-hour timeline from an event's Event Details page. View positioned event blocks and the current-time indicator, tap an empty hour to create a prefilled event, or open event details from a block.
* **Inline Timeline Preview:** Event Details embeds a tappable ±1-hour timeline preview card showing the event's `[eventStart - 1h, eventEnd + 1h]` window (clamped to the `00:00`–`24:00` day) with hourly grid lines, the highlighted target event, overlapping same-day events, all-day event bands, and a red current-time line when viewed on today. The window is computed in whole minutes (overnight and zero-duration events clamp correctly) and renders across all 6 themes and `en`/`ja`. Tapping the card opens the full daily timeline for that date.
* **Automatic Public Holidays:** Automatically populates localized public holidays (`US`, `JP`, `GB`, `KR`, `AU`) based on your timezone and language settings.
* **Event Details:** Review event title, type, schedule, recurrence, timezone, and notification settings in a full-page `EventDetailPage` navigation view. Job events include a read-only shift summary; edit shift details on the Add/Edit Event page. The localized header title stays centered and single-line across themes and action widths. Unknown or missing event categories display a safe fallback label without blocking details. Blank event titles are saved as `New Event` or `新規予定`.
* **Job Shifts from Calendar:** The Calendar add menu includes a quick Add Job Shift action. Select a registered workplace or an unlinked shift; manage workplaces in Job Settings. Unlinked Job events can store their own shift salary. Job shifts support breaks, deductions, multiple named allowance entries, and notifications for Payroll calculations.
* **Browser & In-App Notifications:** Events support multiple distinct reminder offsets, ordered from closest to the event start, with browser notification permissions and duplicate-alert prevention.

### Apple-Style Hybrid Time Picker & Smart Defaults
* **Hybrid Time Selection:** Event and To-Do time fields use a custom picker supporting direct 24-hour keypad entry and quick minute presets (`:00`, `:15`, `:30`, `:45`).
* **Inline Calendar Date Picker:** Date fields in event creation/editing, To-Do forms, birthday settings, and Bonus Pay forms expand a localized month grid in place instead of opening a date dialog or wheel. The calendar includes month navigation, a selected-day circle, a distinct today outline, date bounds where applicable, and layouts styled for all six themes on mobile and desktop.
* **Smart Default Times:** Defaults to the current hour at `:00` when creating a new event, `now + 1 hour` at `:00` when creating a new To-Do, and the previously saved time when editing existing items.
* **Duration Preservation:** Automatically shifts an event's end time to preserve its previous duration whenever the start time is updated.

### Integrated To-Do List
* **Optional Module:** Enable or disable the To-Do List during initial setup or anytime in Settings.

* **Tabs, Sorting & Editing:** The list opens to Active tasks and provides Active, Favorite, and Completed segments. Sort by due date or title (A–Z); Active tasks sorted by due date are grouped into Due (overdue and today), Tomorrow, and Later. Create and edit tasks with Apple-style Cupertino sheets and pickers.

* **Tabs, Sorting & Editing:** The list opens to Active tasks and provides Active, Favorite, and Completed segments. Sort by due date or title (A–Z); Active tasks sorted by due date are grouped into Today, Tomorrow, and Later. Create and edit tasks with Apple-style Cupertino sheets and an inline calendar date picker.

* **Task & Calendar Sync:** Track tasks with categories, priorities (`LOW`, `MEDIUM`, `HIGH`), favorites, a unified notification setting, and optional due times, with two-way linking to calendar events (`isTodo`, `linkedEventId`).

### Payroll
* **Job Profiles:** Add, edit, and delete jobs with a title, place, salary type (`YEARLY`, `MONTHLY`, `DAILY`, or `HOURLY`), and salary amount. Job profiles are stored per account.
* **Job Settings:** Open the Payroll gear to manage jobs, transportation fees (`NONE`, `PER_SHIFT`, or `MONTHLY`), bonus pay, tax calculation, tax rate, fixed monthly deductions, and the payroll target. Japanese accounts default to a 10.21% tax rate and a ¥50,000 target; USD accounts default to 0% and $1,000.
* **Shift-Based Earnings:** Link calendar `Job` events to a job profile to calculate hourly earnings from worked hours or daily earnings from distinct worked dates. Unlinked Job events use their explicit per-shift salary. Shift details include unpaid breaks, per-shift deductions, and meal/bonus/other allowances; configured transportation and allowances increase pay, while breaks and deductions reduce it. Zero-salary shifts do not contribute to worked hours. Monthly and yearly salary profiles contribute their base rates to totals.
* **Bonus Pay:** Add, edit, and delete dated bonuses with an optional job link and notes from Payroll or Job Settings. Monthly and annual income breakdowns add bonus pay to base/shift pay.
* **Payroll Dashboard:** Switch between yearly and monthly periods; review a circular target summary, worked hours, estimates, and per-job totals. Selecting the Payroll tab resets the selected period to the current date. The Gross/withTax control calculates take-home pay using saved tax settings and fixed deductions. Transportation and bonus pay are included in the breakdown.
* **Monthly & Annual Totals:** Review per-job estimates and combined income in USD or JPY, including custom salary amounts for unlinked shifts.

### Account, Profile & Localization
* **No-Login Trial Mode:** Launch with `?trial=true` (or `?mode=trial`) to explore a 20-minute in-memory sandbox preloaded with sample part-time job shifts, bonus pay, payroll tax/target settings, and To-Do items. Create, edit, and delete events, jobs, bonuses, and tasks locally with instant reset or exit controls and zero backend persistence.
* **Guided Initial Setup:** First-time onboarding flow to configure display language and timezone; To-Do List, Payroll, notifications, and Birthday Age Display are enabled by default and can be changed later.
* **App Theme:** Choose System, White, Black, Slate, Sand, or Green in Settings. The selection is persisted locally and applies across the app through its Apple-inspired Material and Cupertino themes.
* **App Icon:** Choose Classic, White, Black, Slate, Sand, or Green in Settings. Native icon-switching handlers are included for iOS and Android; physical-device verification is pending. Web/PWA icons remain static and report that switching is unsupported.
* **Bilingual Support:** Full English (`en`) and Japanese (`ja`) support across both the UI and backend-generated events.
* **Birthday Events:** Saving a birthday creates yearly all-day events from the birth year through `currentYear + 9`. The Settings toggle (`showBirthdayAge`, on by default) controls whether localized event titles include each year's age.
* **Profile & Account Security:** Edit account details, change passwords, request an email-delivered password reset code, log out with confirmation, or permanently delete the account. The Delete Account password dialog remains scrollable above the keyboard and uses a 16px input to prevent mobile browser auto-zoom. Password reset uses SMTP or the Resend HTTPS API; the reset code is not returned by the API.
* **Settings Inquiry Form:** A standard bilingual Contact & Feedback form collects a category, subject, and details. The backend silently creates a GitHub issue and applies fixed triage rules: clear bugs, targeted performance improvements, and minor UI improvements can be assigned to Copilot; database schema, authentication/security, billing/payment, and ambiguous requests wait for owner approval. The owner can disable automatic updates with the single `autoUpdateEnabled` setting. Users receive only a generic confirmation and the API returns only the submission status.
* **Credential Protection & Data Isolation:** Passwords use PBKDF2-HMAC-SHA256 hashing and API access uses signed Bearer tokens. The `User` entity never serializes its password hash, and auth/settings responses use explicit account-and-settings allowlists without event, todo, job, or payroll records. All event, todo, job, and bonus read/write endpoints strictly enforce authenticated-principal ownership.

### API Errors & Input Validation
* Error responses across the REST API use a stable `{"code":"...","error":"..."}` shape with codes such as `VALIDATION_ERROR`, `UNAUTHORIZED`, `NOT_FOUND`, and `INTERNAL_ERROR`. Messages are localized to English or Japanese using the request's `Accept-Language` header; unexpected failures return a generic message, while diagnostic details remain server-side.
* User-entered text is trimmed and stripped of control characters (notes retain line breaks and tabs). Backend validation is authoritative, with matching frontend limits: event title 200 / notes 4,000; job title 120 / place 200; bonus title 120 / notes 4,000; To-Do title 200; inquiry category 32 / subject 200 / details 10,000 characters.

---

## Database (Neon PostgreSQL)

* **Cloud Persistence:** Migrated from local H2/MySQL setups to a managed serverless **PostgreSQL** instance on **Neon** (`sslmode=require`), configured via `SPRING_DATASOURCE_URL`, `SPRING_DATASOURCE_USERNAME`, and `SPRING_DATASOURCE_PASSWORD`.
* **Stored Data Models:**
  * **Users & Preferences:** Account credentials, profile details, birthday metadata, and settings such as `timezone`, `language`, `enableTodoList`, `enablePayroll`, `enableNotifications`, `showBirthdayAge`, `currency`, `taxEnabled`, `taxRatePercent`, `fixedMonthlyDeduction`, `payrollTargetAmount`, and `setupComplete`.
  * **Calendar Events:** Event titles, notes, categories (`eventType`), UTC-normalized timestamps with independent `startTimezone` / `endTimezone`, all-day flags, recurrence rules (`isRepeating`, `repeatType`, `repeatDays`, `endOn`, `repeatEndOn`), per-event notification settings (`isNotificationEnabled`, `notificationMinutesBefore`), and optional job-shift payroll fields (`jobId`, `shiftSalary`, `breakMinutes`, `deductionAmount`, `allowanceType`, `allowanceAmount`).
  * **To-Do Items:** Task titles, descriptions, categories, priorities, completion states, due dates/times, reminder timestamps, and `linkedEventId` references for calendar synchronization.
  * **Job Profiles:** Job title, place, salary type, salary amount, transportation type/amount, and creation time, scoped to the owning user. Calendar events may store an optional `jobId` association.
  * **Bonus Pay:** Bonus title, amount, date, optional job association, and memo, scoped to the owning user.

---

## Caching & Performance Optimizations

* **Year-Scoped Event Cache (`SharedPreferences`):** Calendar events are serialized to JSON and cached locally on the client under `cached_events_<year>`. On app startup or year navigation, cached events render immediately while `fetchEventsFromJava(silent: true)` refreshes data from the backend in the background.
* **Session & Settings Cache:** Authentication state (`auth_token`, `auth_username`, `auth_userId`) and user preferences (`auth_user_settings`) are persisted locally for instant startup before syncing with `GET /api/user/settings`.
* **Logout Cache Invalidation:** Logging out clears all stored authentication keys, cached settings, and `cached_events_*` entries to prevent stale or cross-account data leaks.
* **Cold-Start Mitigation & Smooth Loading:** Fires a non-blocking `GET /api/health` warm-up request on app launch (`main()`) alongside UptimeRobot health checks to wake Render's free-tier container early, and delays the loading overlay by `100ms` (`showLoadingIfNeeded`) to avoid spinner flicker on fast responses.

---

## Project Architecture

```text
ScheduleCalendar/
├── calendar_frontend/          # Flutter (Dart) web & cross-platform client
│   ├── lib/
│   │   ├── main.dart               # Calendar views, caching, navigation & app state
│   │   ├── login_page.dart         # Login, registration & password reset
│   │   ├── initialSetupPage.dart   # First-time onboarding & UserAppSettings model
│   │   ├── settings_page.dart      # Profile, preferences, inquiries, security & account controls
│   │   ├── EventDetailPage.dart    # Event details, editing & recurrence deletion
│   │   ├── custom_repeat_multi_select_sheet.dart # Apple-style repeat month/day selector
│   │   ├── app_theme.dart          # Persisted theme presets and app-wide palettes
│   │   ├── input_limits.dart       # Shared client-side text sanitization and limits
│   │   ├── app_icon_service.dart   # Platform app icon selection bridge
│   │   ├── job_setting_page.dart   # Job, bonus, transportation & tax settings
│   │   ├── payroll_models.dart     # Job and bonus API models
│   │   ├── calendar_job_selector.dart # Shared Calendar job selector and inline creator
│   │   ├── payroll_page.dart       # Payroll estimates, jobs and bonuses
│   │   ├── event_model.dart        # DailyEvent model & timezone conversion helpers
│   │   ├── todo_list_page.dart     # Task list, filters, hybrid time picker & event linking
│   │   ├── trial_mode_service.dart # 20-minute in-memory trial sandbox & sample data
│   │   └── notification_service.dart
│   └── test/                       # Flutter model, payroll, settings & widget tests
├── calendar_backend/           # Spring Boot (Java 17) REST API
│   ├── pom.xml
│   ├── src/main/java/com/keito/calendar_backend/
│   │   ├── AuthController.java     # Auth, password management & profile settings endpoints
│   │   ├── ApiErrorAdvice.java     # Standardized localized REST error handling
│   │   ├── ApiErrorResponse.java   # Stable public error response payload
│   │   ├── TextInputRules.java     # Backend text sanitization and field length limits
│   │   ├── AuthService.java        # Token signing, password hashing & birthday event helper
│   │   ├── EventController.java    # Event CRUD, recurrence expansion & holiday sync
│   │   ├── JobController.java      # Authenticated job-profile CRUD
│   │   ├── Job.java                # Job profile and salary fields
│   │   ├── BonusPayController.java # Authenticated bonus-pay CRUD
│   │   ├── BonusPay.java           # Bonus pay fields
│   │   ├── TodoController.java     # To-Do CRUD & linked event synchronization
│   │   ├── UserController.java     # Initial setup & user preferences endpoints
│   │   ├── InquiryController.java  # Authenticated Settings inquiry endpoint
│   │   ├── InquiryRequest.java     # Inquiry request payload
│   │   ├── InquiryService.java     # GitHub issue creation & Copilot classification
│   │   └── WebConfig.java          # CORS configuration
│   └── src/test/                  # Backend unit and integration tests
├── .github/
│   ├── copilot-instructions.md     # Contribution and task workflow rules
│   └── workflows/                  # GitHub Pages deployment and inquiry triage
├── README.md
└── UI_FLOW.md
```

---

## Core API Endpoints

| Domain | Method & Endpoint | Description |
| :--- | :--- | :--- |
| **Auth** | `POST /api/auth/register`, `POST /api/auth/login` | Create an account or authenticate with username/email |
| **Auth** | `POST /api/auth/forgot-password`, `POST /api/auth/reset-password` | Email a reset code to the registered address, then set a new password |
| **Auth** | `POST /api/auth/change-password` | Change the authenticated user's password |
| **Account** | `PUT /api/auth/settings`, `DELETE /api/auth/account` | Update profile/preferences or permanently delete account |
| **Events** | `GET /api/events?targetYear={year}`, `POST /api/events` | Fetch user events (with yearly/holiday/birthday sync) or create events |
| **Events** | `PUT /api/events/{id}`, `DELETE /api/events/{id}`, `DELETE /api/events/future/{id}` | Update an event, delete a single event, or delete future occurrences |
| **Todos** | `GET /api/todos`, `POST /api/todos`, `PUT /api/todos/{id}`, `DELETE /api/todos/{id}` | Manage to-do items and synced calendar tasks |
| **Todos** | `PATCH`, `PUT`, or `POST /api/todos/{id}/toggle` and `/favorite` | Toggle completion and favorite state |
| **User** | `GET /api/user/settings`, `PUT /api/user/settings` | Retrieve or save preferences, tax settings, deductions, and payroll target |
| **Jobs** | `GET /api/jobs`, `POST /api/jobs` | List the authenticated user's jobs or create a job profile, including transportation settings |
| **Jobs** | `PUT /api/jobs/{id}`, `DELETE /api/jobs/{id}` | Update or delete a job profile; deleting a job unlinks its calendar events and bonuses |
| **Bonuses** | `GET /api/bonuses`, `POST /api/bonuses` | List or create bonus-pay records, optionally linked to an owned job |
| **Bonuses** | `PUT /api/bonuses/{id}`, `DELETE /api/bonuses/{id}` | Update or delete an authenticated user's bonus-pay record |
| **Inquiries** | `POST /api/inquiries` | Submit an authenticated Settings inquiry; the client receives only `{"status":"submitted"}` while GitHub issue triage details remain internal |
| **Health** | `GET /api/health` | Service health check and cold-start warm-up endpoint |

---

## Local Development Setup

### 1. Backend (`calendar_backend`)
1. Configure a `.env` file in `calendar_backend/` with your PostgreSQL connection and app secret:
   ```env
   SPRING_DATASOURCE_URL=jdbc:postgresql://<your-neon-host>/neondb?sslmode=require
   SPRING_DATASOURCE_USERNAME=<your-db-user>
   SPRING_DATASOURCE_PASSWORD=<your-db-password>
   AUTH_SECRET=<a-long-random-secret>
   GITHUB_TOKEN=<GitHub-token-with-issues-write-access>
   ```
   `GITHUB_TOKEN` is required for the Settings inquiry form to create repository issues. The repository must have the `user-inquiry`, `copilot-auto-update`, and `needs-owner-approval` labels; the workflow grants Copilot assignment only to issues carrying `copilot-auto-update`.
2. Configure email delivery if you want to use password reset:
   ```env
   MAIL_HOST=<smtp-host>
   MAIL_PORT=587
   MAIL_USERNAME=<smtp-username>
   MAIL_PASSWORD=<smtp-password>
   MAIL_FROM=<verified-sender-address>
   ```
   SMTP uses authentication and STARTTLS by default; override these with `MAIL_SMTP_AUTH` and `MAIL_SMTP_STARTTLS_ENABLE` if needed. Alternatively, set `RESEND_API_KEY` to send reset emails over Resend's HTTPS API instead of SMTP; `MAIL_FROM` is required for either provider.
3. Start the Spring Boot server on `http://localhost:8080`:
   ```bash
   cd calendar_backend
   set -a && source .env && set +a
   ./mvnw spring-boot:run
   ```

### 2. Frontend (`calendar_frontend`)
Run the Flutter web client pointed at your local backend:
```bash
cd calendar_frontend
flutter pub get
flutter run -d chrome --dart-define=BACKEND_BASE_URL=http://localhost:8080
```
`BACKEND_BASE_URL` is a Flutter compile-time define; if omitted, the app uses the deployed backend URL.

Run the analyzer, Flutter tests, and backend compile check with:
```bash
(cd calendar_frontend && flutter analyze --no-fatal-infos && flutter test)
(cd calendar_backend && ./mvnw test-compile)
```

### Build
Build the backend package and local Flutter web bundle with:
```bash
(cd calendar_backend && set -a && source .env && set +a && ./mvnw clean package)
(cd calendar_frontend && flutter build web --release --dart-define=BACKEND_BASE_URL=http://localhost:8080)
```

The GitHub Pages deployment workflow builds the web app with the `/ScheduleCalendar/` base path and deploys it from `main`. See [`.github/workflows/deploy_web.yml`](.github/workflows/deploy_web.yml) and [`.github/workflows/copilot-inquiry-trigger.yml`](.github/workflows/copilot-inquiry-trigger.yml).

## Contribution Workflow

Follow [`.github/copilot-instructions.md`](.github/copilot-instructions.md) for the canonical workflow:
1. For each new task that adds or edits code or documentation, create a GitHub Issue with a `- [ ]` checklist before branching or editing files.
2. Use a dedicated branch created from up-to-date `main` and one pull request per task. Verify the change and update the issue checklist as work is completed.
3. Include `Closes #<issue-number>` in the pull request only when every checklist item is complete and verified. Otherwise, leave the issue open, omit the closing reference, and comment with the remaining work.
4. Before every commit and pull request, update `README.md`, `PROGRESS.md`, and `NEXT_STEPS.md` in the same task branch. Keep the README accurate when features, APIs, settings, environment variables, or setup/build instructions change.
5. Cline follows the same project rules through the root `.clinerules` file.
