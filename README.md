# MyManager

## Overview

A full-stack schedule, task, and part-time income management application built with [Flutter](https://flutter.dev/) ([Dart](https://dart.dev/)) and [Spring Boot](https://spring.io/projects/spring-boot) (Java 17).

The application name is **MyManager**. The GitHub repository and deployment URL retain the name `ScheduleCalendar` to preserve existing links shared in job applications.

- **Live Web App:** https://schedulecalendar.pages.dev/
- **Interactive 20-Minute Trial Demo (No Login Required):** https://schedulecalendar.pages.dev/trial

The backend runs on [Render](https://render.com/)'s free tier, so the first request after inactivity may take 30-50 seconds to wake up.

The trial route, `?trial=true`, and `?mode=trial` are supported. Trial mode provides a client-side in-memory sandbox preloaded with sample shifts, payroll targets, and to-dos with zero backend persistence.

## Tech Stack & External Services

- **Frontend:** [Flutter](https://flutter.dev/) ([Dart](https://dart.dev/) ^3.11.5) with table_calendar (^3.2.0), http (^1.6.0), intl (^0.20.2), shared_preferences (^2.5.6), web (^1.1.0), cupertino_icons (^1.0.8), and flutter_lints (^6.0.0).
- **Frontend Hosting & CI/CD:** [Cloudflare Pages](https://pages.cloudflare.com/) (`https://schedulecalendar.pages.dev/`), deployed via [GitHub Actions](https://github.com/features/actions) and [Wrangler](https://developers.cloudflare.com/workers/wrangler/) using `.github/workflows/deploy_web.yml`.
- **Backend:** [Spring Boot](https://spring.io/projects/spring-boot) 3.5.13 on Java 17, [Docker](https://www.docker.com/) multi-stage build with [eclipse-temurin](https://adoptium.net/):17-jdk-alpine and [eclipse-temurin](https://adoptium.net/):17-jre-alpine, Spring Web, Spring Data JPA, Spring Mail, Spring Actuator, `nl.martijndwars:web-push:5.1.1`, and `org.bouncycastle:bcprov-jdk18on:1.85`. Tests use `spring-boot-starter-test` and [H2](https://www.h2database.com/).
- **Backend Hosting:** [Render](https://render.com/) Docker Free tier at `https://calendar-backend-qhny.onrender.com`.
- **Database:** [PostgreSQL](https://www.postgresql.org/) on [Neon](https://neon.tech/) (serverless, `sslmode=require`) with [HikariCP](https://github.com/brettwooldridge/HikariCP) tuned for [Neon](https://neon.tech/)’s 5-minute auto-sleep: `maximum-pool-size=5`, `minimum-idle=0`, `idle-timeout=240000`, `max-lifetime=600000`, and `connection-timeout=30000`.
- **Email Delivery:** [Resend](https://resend.com/) HTTPS API (`https://api.resend.com/emails`) or SMTP (`spring.mail.*`) for password reset emails.
- **Web Push:** VAPID-based browser push notifications through `push-sw.js`.
- **Availability Monitoring:** [UptimeRobot](https://uptimerobot.com/) monitors `/api/health`.
- **Public Holidays & Seasonal Events:** Public holidays are currently served from the [PostgreSQL](https://www.postgresql.org/) `public_holidays` table through `GET /api/holidays`; seasonal/cultural events are loaded from bundled `assets/data/seasonal_events.json`. Public holiday retrieval is planned to migrate to the [Nager.Date Public Holiday API](https://date.nager.at/) (`https://date.nager.at/`). [Nager.Date](https://date.nager.at/) covers public/national holidays only; seasonal/cultural events remain backed by `seasonal_events.json`.
- **Feedback / Inquiries:** An authenticated in-app inquiry form forwards feedback to the [GitHub Issues API](https://docs.github.com/en/rest/issues) for manual review.

## Key Features

- **Multi-Timezone Calendar & Recurring Events:** Month view and continuous Year view for 1920-2100, consistent headers, search by title/type, independent start/end timezones normalized to UTC, recurring series (Daily/Weekly/Biweekly/Monthly/Yearly/Custom with multi-select sheets, read-only in `EventDetailPage`), 24-hour daily timeline, embedded +/-1h timeline preview card in `EventDetailPage`, public holidays through `GET /api/holidays`, seasonal events from `seasonal_events.json`, quick Add Job Shift action, unlimited sorted reminder slots, and safe fallback labels.
- **Wheel-Style Time Picker, Inline Calendar Date Picker & Smart Defaults:** Wheel/drum-style `CupertinoDatePicker` with `CupertinoDatePickerMode.time` and 24-hour format for event start/end times and time selection on To-Do items, inline expandable localized calendar grid, smart default times, and duration preservation.
- **Integrated To-Do List:** Tabs, Sorting & Editing: Active/Favorite/Completed segments; sorting by due date or title; date-grouped active tasks; Cupertino sheets and inline calendar date picker. An optional module toggle and two-way calendar sync are supported.
- **Payroll:** Job profiles, Job Settings with transportation modes `NONE`/`PER_SHIFT`/`MONTHLY`, tax rate, fixed monthly deductions, and targets. JPY defaults to 10.21% tax and 50,000 deductions; USD defaults to 0% tax and 1,000 deductions. Shift-based earnings include breaks, deductions, allowances, unlinked shift salary, Bonus Pay, and Gross/withTax dashboards.
- **Account, Profile, Reliability & Localization:** 20-minute no-login Trial Mode. For database compute-limit outages (`DB_COMPUTE_LIMIT`), `DbUnavailablePage` presents a blocking bilingual outage screen, automatically recovers when the service becomes available, and offers switching to the 20-minute Trial Mode sandbox. [Render](https://render.com/) free-tier cold starts may take 30-50 seconds.
- Guided initial onboarding is implemented through `onboarding_setup_page.dart` and `user_app_settings.dart`.
- App Theme supports all 11 presets: System, White, Black, Slate, Sand, Green, Blue, Indigo, Coral, Lavender, and Amber. Black, Slate, and Indigo are dark mode presets.
- App Icon provides all 10 selectable styles (`AppIconStyle`, `assets/icons/app_icon_*.png`): Classic, White, Black, Slate, Sand, Green, Red, Pink, Yellow, and Purple. They are configured in iOS through `Assets.xcassets`, `Info.plist`, and `AppDelegate.swift`, and in Android through `res/mipmap-*`, `AndroidManifest.xml`, and `MainActivity.kt`; web/PWA icons remain static and physical-device launcher icon verification is pending.
- Bilingual English (`en`) and Japanese (`ja`) localization, birthday events with optional age display, profile and account security using PBKDF2-HMAC-SHA256 and signed Bearer tokens, a keyboard-safe Delete Account dialog, and [Resend](https://resend.com/) or SMTP password reset. The Settings Inquiry Form forwards authenticated submissions for manual review; users should not include sensitive information.
- Restricted owner administration and internal operational/notification features exist on the backend; implementation details are intentionally omitted from this public README.

### API Errors & Input Validation

API responses use `{"code":"...","error":"..."}` and are localized with `Accept-Language` for `en` or `ja`.

Verified status/domain codes include:

- `VALIDATION_ERROR` (400)
- `UNAUTHORIZED` (401)
- `FORBIDDEN` (403)
- `NOT_FOUND` (404)
- `CONFLICT` (409)
- `METHOD_NOT_ALLOWED` (405)
- `NOT_ACCEPTABLE` (406)
- `UNSUPPORTED_MEDIA_TYPE` (415)
- `RATE_LIMITED` (429)
- `SERVICE_UNAVAILABLE` (502/503/504)
- `INTERNAL_ERROR`
- `DB_COMPUTE_LIMIT`
- `INVALID_RESET_CODE`
- `INVALID_RESET_GRANT`
- `PASSWORD_TOO_SHORT`
- `INVALID_CREDENTIALS`

Character limits: event title 200 / notes 4,000; job title 120 / place 200; bonus title 120 / notes 4,000; To-Do title 200; inquiry category 32 / subject 200 / details 10,000.

## Roadmap (Planned)

- Migrate public holiday retrieval from the `public_holidays` [PostgreSQL](https://www.postgresql.org/) table to the [Nager.Date Public Holiday API](https://date.nager.at/) (`https://date.nager.at/`). Seasonal/cultural events remain powered by `assets/data/seasonal_events.json`.
- Complete physical-device launcher icon verification on iOS and Android.

## Database ([Neon](https://neon.tech/) [PostgreSQL](https://www.postgresql.org/))

Managed serverless [PostgreSQL](https://www.postgresql.org/) on [Neon](https://neon.tech/) (`sslmode=require`) with [HikariCP](https://github.com/brettwooldridge/HikariCP) tuned for 5-minute auto-sleep.

Main data models include Users & Preferences, Calendar Events, To-Do Items, Job Profiles, Bonus Pay, Push Subscriptions, and Public Holidays.

## Caching & Performance Optimizations

The frontend uses year-scoped `cached_events_<year>`, session/settings caches in `SharedPreferences`, logout cache invalidation, non-blocking `/api/health` warm-up on launch, and a 100ms delayed loading overlay.

## Project Architecture

```text
ScheduleCalendar/
├── README.md
├── .github/
│   ├── copilot-instructions.md
│   └── workflows/
│       └── deploy_web.yml
├── calendar_backend/
│   ├── Dockerfile
│   ├── mvnw
│   ├── pom.xml
│   └── src/
│       ├── main/
│       │   ├── java/com/keito/calendar_backend/
│       │   └── resources/
│       └── test/
└── calendar_frontend/
    ├── analysis_options.yaml
    ├── pubspec.yaml
    ├── pubspec.lock
    ├── assets/
    │   ├── data/
    │   │   └── seasonal_events.json
    │   └── icons/
    ├── lib/
    │   ├── EventDetailPage.dart
    │   ├── app_icon_picker_page.dart
    │   ├── app_icon_service.dart
    │   ├── app_theme.dart
    │   ├── backend_availability_service.dart
    │   ├── birthday_celebration_dialog.dart
    │   ├── calendar_job_selector.dart
    │   ├── custom_repeat_multi_select_sheet.dart
    │   ├── db_unavailable_page.dart
    │   ├── event_model.dart
    │   ├── inline_calendar_date_picker.dart
    │   ├── input_limits.dart
    │   ├── job_setting_page.dart
    │   ├── login_page.dart
    │   ├── main.dart
    │   ├── notification_service.dart
    │   ├── notification_service_stub.dart
    │   ├── notification_service_web.dart
    │   ├── payroll_models.dart
    │   ├── payroll_page.dart
    │   ├── seasonal_events_service.dart
    │   ├── settings_page.dart
    │   ├── timezone_picker.dart
    │   ├── todo_list_page.dart
    │   ├── todo_model.dart
    │   ├── trial_mode_service.dart
    │   ├── user_app_settings.dart
    │   └── widgets/
    │       └── onboarding_setup_page.dart
    ├── test/
    └── web/
        ├── _redirects
        └── push-sw.js
```

## Core API Endpoints

- **Auth:** register, login, password reset request/grant, and signed Bearer token authentication.
- **Account:** profile, password, and account deletion operations.
- **Events:** create, update, delete, and list calendar events.
- **Todos:** create, update, delete, favorite, and complete task operations.
- **User:** preferences and app settings.
- **Jobs:** job profile and shift settings.
- **Bonuses:** bonus pay records.
- **Holidays:** `GET /api/holidays?year={year}&countries={codes}`.
- **Inquiries:** `POST /api/inquiries` forwards brief authenticated feedback for manual review.
- **Health:** `GET /api/health`, `GET /api/db-status`.
- **Push:** authenticated `GET /api/push/vapid-public-key`, `POST /api/push/subscribe`, and `DELETE /api/push/subscribe?endpoint={endpoint}`.

## Local Development Setup

Create `calendar_backend/.env` using the following key names only:

```text
SPRING_DATASOURCE_URL
SPRING_DATASOURCE_USERNAME
SPRING_DATASOURCE_PASSWORD
SPRING_JPA_DDL_AUTO
AUTH_SECRET
RESEND_API_KEY
MAIL_HOST
MAIL_PORT
MAIL_USERNAME
MAIL_PASSWORD
MAIL_SMTP_AUTH
MAIL_SMTP_STARTTLS_ENABLE
MAIL_FROM
VAPID_PUBLIC_KEY
VAPID_PRIVATE_KEY
VAPID_SUBJECT
GITHUB_TOKEN
```

`SPRING_JPA_DDL_AUTO` is optional and defaults to `update`. For email reset, configure either `RESEND_API_KEY` for the Resend HTTPS API or the `MAIL_*` SMTP values. `GITHUB_TOKEN` enables creating feedback issues. Web Push variables are optional.

Backend:

```bash
cd calendar_backend && set -a && source .env && set +a && ./mvnw spring-boot:run
```

Frontend:

```bash
flutter pub get
flutter run -d chrome --dart-define=BACKEND_BASE_URL=http://localhost:8080
flutter build web --release --dart-define=BACKEND_BASE_URL=http://localhost:8080
```

Verification:

```bash
flutter analyze --no-fatal-infos
flutter test
./mvnw test-compile
```

### Deployment

The web app deploys to [Cloudflare Pages](https://pages.cloudflare.com/) through `.github/workflows/deploy_web.yml` using [Wrangler](https://developers.cloudflare.com/workers/wrangler/). The backend deploys as a [Docker](https://www.docker.com/) container on [Render](https://render.com/) using `calendar_backend/Dockerfile` and `./mvnw`.

Desktop platform folders (`linux/`, `macos/`, `windows/`) and `mvnw.cmd` have been removed. Desktop targets can be regenerated later with:

```bash
flutter create --platforms=linux,macos,windows .
```

## Contribution Workflow & Issues

Align changes with `.github/copilot-instructions.md` and track remaining work and physical-device verification in [GitHub Issues](https://docs.github.com/en/rest/issues).

## Copyright

© 2026 Keito Matsuda. All rights reserved.
