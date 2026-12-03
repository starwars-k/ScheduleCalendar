# Next Steps

## In Progress

- **UI Model Alignment & Priority Bug/Security Queue** — `UI Models.md` checklist, Delete Account keyboard zoom-up fix, and backend security/password-reset fixes synced into `NEXT_STEPS.md`, `PROGRESS.md`, and `UI_FLOW.md` ahead of Copilot execution.

## Recently Completed

- **Login page language toggle vertical spacing** ([PR #73](https://github.com/starwars-k/ScheduleCalendar/pull/73), [Issue #71](https://github.com/starwars-k/ScheduleCalendar/issues/71)) — moved the `日本語 / English` toggle down to `top: 52, right: 20` on `LoginPage` so it sits comfortably below the top edge on both Web and mobile viewports, with widget coordinate regression coverage.
- **Inline timeline preview card on Event Details** ([Issue #67](https://github.com/starwars-k/ScheduleCalendar/issues/67)) — replaced the standalone "View Day Timeline" button with a tappable inline ±1h timeline preview card supporting midnight clamping, overnight events, `isAllDay`, zero-duration events, all 6 themes, and `en`/`ja`.
- **Event Details full-page navigation & removal of Day/Time Log** ([Issue #64](https://github.com/starwars-k/ScheduleCalendar/issues/64)) — opened `EventDetailPage` as a full page (`MaterialPageRoute`) and removed the obsolete `"Day/Time Log"` section label.
- **Event Details header layout** ([PR #63](https://github.com/starwars-k/ScheduleCalendar/pull/63), [Issue #62](https://github.com/starwars-k/ScheduleCalendar/issues/62)) — safe-area-inset rounded sheet and centered localized title, with English/Japanese and light/dark regression tests.
- **Event Details blank-screen fix** ([PR #61](https://github.com/starwars-k/ScheduleCalendar/pull/61), [Issue #60](https://github.com/starwars-k/ScheduleCalendar/issues/60)) — safe fallback for missing event categories and Navigator regression coverage.

## Next Priorities

1. **[TOP PRIORITY] Fix viewport zoom-up / layout error when opening the keyboard in Delete Account** (`calendar_frontend/lib/settings_page.dart`, `calendar_frontend/web/index.html`):
   - **Root-Cause & UI Fix:** Fix the mobile/Web zoom-up and dialog layout breakage triggered when focusing the confirmation input field and opening the on-screen keyboard inside the **Delete Account** confirmation dialog on `SettingsPage` (ensure input font size is at least `16px` to prevent mobile Safari/Chrome auto-zoom, configure viewport/keyboard-inset handling cleanly in `web/index.html` and `settings_page.dart`, and keep the confirmation dialog scrollable and centered above `MediaQuery.viewInsets.bottom`).
   - **Tests & Docs:** Add widget regression tests in `calendar_frontend/test/` verifying Delete Account dialog input font size (`>= 16.0`) and keyboard-inset layout stability, run `flutter analyze --no-fatal-infos` and `flutter test`, and update `README.md`, `UI_FLOW.md`, `PROGRESS.md`, and `NEXT_STEPS.md`.

2. **Harden `User` entity and builders to prevent exposing non-user domain data (`DailyEvent`, `Todo`, `Payroll`)** (`calendar_backend/src/main/java/com/keito/calendar_backend/`):
   - Audit `User.java`, user builders/constructors, and all auth/user response DTOs (`AuthController.java`, `UserController.java`, `AuthService.java`) to ensure non-user domain records (`DailyEvent`, `TodoItem`, `Job`, `BonusPay` / Payroll records) cannot be referenced, built, traversed, or serialized from `User` objects.
   - Add backend unit/integration tests verifying that `User` builders and user/auth JSON payloads strictly contain only user account/settings fields with zero leakage of events, todos, or payroll data, then run `./mvnw test-compile` and `./mvnw test`.

3. **Fix `Forgot Password` email delivery failure** (`calendar_backend/src/main/java/com/keito/calendar_backend/AuthController.java`, `AuthService.java`, `pom.xml`, and `calendar_frontend/lib/login_page.dart` if needed):
   - Diagnose and fix why `POST /api/auth/forgot-password` fails to send the password reset code email (verify Resend HTTPS API / SMTP configuration handling, `MAIL_FROM` / `RESEND_API_KEY` environment variable resolution, HTTP client/exception handling, and silent failure paths so reset emails reliably dispatch).
   - Add backend tests mocking/verifying password-reset email dispatch and localized error/success handling without exposing reset codes in API responses, then run `./mvnw test-compile` and `./mvnw test`.

4. **Refine `EventDetailPage` layout, compact timeline preview, Timeline View back button, read-only Job summary, and sorted multi-notifications** (`calendar_frontend/lib/EventDetailPage.dart`, `calendar_frontend/lib/main.dart`, and backend event model/API if needed):
   - **Keep existing core sections unchanged:** Keep `Title`, `Schedule`, `Event Type`, `Memo`, and `Delete Event` in their current layout and behavior.
   - **Compact Timeline Preview (`Event Start – Event End` only):**
     - Remove the `"Timeline View"` header text and `"(±1h window)"` / `"(±1時間枠)"` caption text from the inline timeline preview card on `EventDetailPage`.
     - Display only the `Event Start – Event End` time range inside the preview card while keeping tap navigation (`ValueKey('event-detail-view-timeline')`) to the full Day Timeline view across all 6 themes and `en`/`ja`.
   - **Top-left Back Button on Timeline View:**
     - Add a top-left back button inside the Timeline View screen so users can navigate directly back to `EventDetailPage`.
   - **Read-Only Job Section on `EventDetailPage` (when `eventType == Job`):**
     - Display a read-only Job summary section showing Workplace, Salary, Break Time, Transportation & Allowances, and Estimated Earnings for that day.
     - Remove inline editing controls for Shift Payroll, Break Time, Deduction, etc. from `EventDetailPage` (allow editing only on the Add/Edit Event page).
   - **Unlimited & Sorted Notifications on `EventDetailPage`:**
     - Allow adding any number of notification reminders: once a notification time is selected, automatically append a new notification slot below it.
     - Automatically sort configured notifications top-to-bottom in ascending order of proximity to the event start time (closest to event start first), persisted across frontend and backend event updates.
   - **Tests & Docs:** Update `calendar_frontend/test/event_detail_page_test.dart` (and backend tests if notification payload fields change), run `flutter analyze --no-fatal-infos` and `flutter test`, and update `README.md`, `UI_FLOW.md`, `PROGRESS.md`, and `NEXT_STEPS.md`.

5. **Refine Add / Edit Event Page UI (borderless inputs, Job shift controls, and sorted multi-notifications)** (`calendar_frontend/lib/main.dart`, `calendar_frontend/lib/EventDetailPage.dart`, `calendar_frontend/lib/calendar_job_selector.dart`):
   - Keep page title centered; remove rectangle borders (`OutlineInputBorder` / box frames) from `Title` and `Memo` input fields.
   - Show `isAllDay` toggle only when `isTodo` is OFF; refine `Repeat End Date` Apple picker UI when `Repeat` is ON and `Repeat End` is ON.
   - When `eventType == Job`:
     - Restrict `workPlace` selection to registered workplaces plus single/unlinked shift (`単発`), disabling inline `+ New Job` creation from this screen.
     - Include break time (`休憩時間`), an item-by-item allowance builder (add custom allowance entries one by one with name and amount), and a total shift earnings (`合計給与`) summary.
   - Support unlimited notifications with automatic addition of a new slot below when a time is set, sorted top-to-bottom by closest time before the event.

6. **Refine Calendar Page search UI, Welcome Event timezone, delete toast, fixed calendar height, and inline date picker** (`calendar_frontend/lib/main.dart`):
   - Support searching events by Title or Event Type using pull-down & pop-up button UI for Type selection.
   - Set `"Welcome Calendar Event"` timezone to the user's selected timezone.
   - Display a small notification (Toast / SnackBar) when an event is deleted, matching Todo deletion.
   - Remove dynamic calendar resizing when scrolling the boundary between the calendar and the event list.
   - Adjust inline layout of the Apple Year Calendar / date pickers.

7. **Refine To-Do List Page segments, Due Date grouping, inline Apple Date Picker, and unified Notifications** (`calendar_frontend/lib/todo_list_page.dart`):
   - Keep only `Active` (leftmost), `Favorite`, and `Completed` segments (remove `All`).
   - Inside `Active` when sorted by Due Date, group and sort items top-to-bottom into `Today`, `Tomorrow`, and `Later` (`それ以降`).
   - Replace standalone `Reminder` controls with unified `Notification` settings consistent with Calendar events.
   - Switch the Date Picker to an Apple UI inline layout picker.

8. **Refine Initial Settings Page, Settings Birthday dropdown, and bottom navigation spacing** (`calendar_frontend/lib/initialSetupPage.dart`, `calendar_frontend/lib/settings_page.dart`, `calendar_frontend/lib/main.dart`):
   - On Initial Settings Page, include `"Welcome"` user greeting header and `Theme Setting` alongside `Language`, `Timezone`, `Todo List`, and `Payroll`.
   - On Settings Page, tapping the Birthday row opens a drop-down toggle to switch Birthday Age Display (`ON` / `OFF`).
   - Equalize horizontal spacing across the bottom navigation bar buttons (`Calendar`, `Todo`, `Payroll`, `Settings`).

9. **Fix Job Setting Page header/sheet layout, per-workplace settings, Monthly/Yearly Target selection, and cold-start resilience** (`calendar_frontend/lib/job_setting_page.dart`, `calendar_frontend/lib/payroll_page.dart`, `calendar_frontend/lib/payroll_models.dart`):
   - Align `JobSettingPage` top header styling with the unified `Payroll` / `Calendar` / `Todo` page header format (fix top blur/clipping).
   - Fix `addNewWorkPlace` bottom button layout so it is always tappable, and improve loading UI during Render cold-start lag (with automatic retry for `/api/jobs`, `/api/bonuses`, `/api/user/settings`).
   - Support per-workplace configuration (`Title`, `Place`, `Yearly` / `Monthly` / `Daily` / `Hourly` salary type, salary per period, transportation allowance, and income tax percentage) and `Monthly & Yearly Target` mode/amount selection.

10. **Verify physical iOS and Android launcher icons** — test all six icon styles on physical iOS and Android devices and close [Issue #51](https://github.com/starwars-k/ScheduleCalendar/issues/51) once confirmed. Web/PWA icons remain static.