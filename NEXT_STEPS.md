# Next Steps

## Recently Completed

- **Harden `User` entity & response data isolation** ([PR #77](https://github.com/starwars-k/ScheduleCalendar/pull/77), [Issue #76](https://github.com/starwars-k/ScheduleCalendar/issues/76)) — added `@JsonIgnore` on `User.getPasswordHash()` and verified zero `DailyEvent`, `TodoItem`, `Job`, or `BonusPay` leakage in `User` builders and auth/settings JSON payloads (33 backend tests passed).
- **Delete Account keyboard-safe confirmation** ([PR #75](https://github.com/starwars-k/ScheduleCalendar/pull/75), [Issue #74](https://github.com/starwars-k/ScheduleCalendar/issues/74)) — set 16px password input, scrollable keyboard-inset dialog, and device-width web viewport without disabling zoom.
- **Login page language toggle vertical spacing** ([PR #73](https://github.com/starwars-k/ScheduleCalendar/pull/73), [Issue #71](https://github.com/starwars-k/ScheduleCalendar/issues/71)) — moved `日本語 / English` toggle to `top: 52, right: 20`.

## Next Priorities (Copilot Cloud Agent Queue — 1 PR per Screen/Domain)

1. **Fix `Forgot Password` email delivery failure** (`calendar_backend/src/main/java/com/keito/calendar_backend/AuthController.java`, `AuthService.java`):
   - Diagnose and fix why `POST /api/auth/forgot-password` fails to send the password reset code email (check Resend HTTPS API / SMTP config resolution, `MAIL_FROM` / `RESEND_API_KEY` handling, HTTP client error handling, and silent failure paths).
   - Verify with `./mvnw test-compile` and targeted auth tests (`./mvnw test -Dtest=AuthControllerTest`). Update only `NEXT_STEPS.md`.

2. **Refine `EventDetailPage` & Day Timeline navigation** (`calendar_frontend/lib/EventDetailPage.dart`, `calendar_frontend/lib/main.dart`):
   - Keep `Title`, `Schedule`, `Event Type`, `Memo`, and `Delete Event` unchanged.
   - Compact inline timeline preview: remove `"Timeline View"` and `"(±1h window)"` / `"(±1時間枠)"` labels so only `Event Start – Event End` is shown while preserving tap navigation (`ValueKey('event-detail-view-timeline')`).
   - Add a top-left back button on the Day Timeline screen to return directly to `EventDetailPage`.
   - When `eventType == Job`, show a read-only Job summary (Workplace, Salary, Break Time, Transportation & Allowances, Estimated Earnings for that day) and remove inline shift-payroll editing from `EventDetailPage`.
   - Support unlimited notifications on `EventDetailPage`: selecting a time automatically appends a new slot below, sorted top-to-bottom by closest time before the event start.
   - Verify with `flutter analyze --no-fatal-infos` and `flutter test test/event_detail_page_test.dart`. Update only `NEXT_STEPS.md`.

3. **Refine Add / Edit Event Page UI & Job shift controls** (`calendar_frontend/lib/main.dart`, `calendar_frontend/lib/EventDetailPage.dart`, `calendar_frontend/lib/calendar_job_selector.dart`):
   - Show `isAllDay` toggle only when `isTodo` is OFF; use an Apple picker for `Repeat End Date` when `Repeat` and `Repeat End` are ON.
   - When `eventType == Job`, restrict `workPlace` selection to registered workplaces plus single/unlinked shift (`単発`) without inline `+ New Job`, and provide break time (`休憩時間`), item-by-item custom allowance entries (name + amount), and a total shift earnings (`合計給与`) preview.
   - Support unlimited notifications with automatic slot addition below and closest-to-start sorting.
   - Verify with `flutter analyze --no-fatal-infos`. Update only `NEXT_STEPS.md`.

4. **Refine Calendar Page search, timezone, delete toast, fixed height & inline date picker** (`calendar_frontend/lib/main.dart`):
   - Support searching events by Title or Event Type using pull-down & pop-up button UI for Type selection.
   - Set `"Welcome Calendar Event"` timezone to the user's selected timezone.
   - Show a small Toast / SnackBar notification when an event is deleted (matching Todo deletion).
   - Lock calendar height so scrolling the boundary between the calendar and event list does not resize the calendar, and refine Apple Year Calendar / inline date picker layout.
   - Verify with `flutter analyze --no-fatal-infos`. Update only `NEXT_STEPS.md`.

5. **Refine To-Do List Page segments, Due Date grouping, inline picker & unified notifications** (`calendar_frontend/lib/todo_list_page.dart`):
   - Keep only `Active` (leftmost), `Favorite`, and `Completed` segments (remove `All`).
   - In `Active` sorted by Due Date, group items top-to-bottom into `Today`, `Tomorrow`, and `Later` (`それ以降`).
   - Replace standalone `Reminder` controls with unified `Notification` settings consistent with Calendar events, and switch Date Picker to an Apple inline layout picker.
   - Verify with `flutter analyze --no-fatal-infos`. Update only `NEXT_STEPS.md`.

6. **Fix Job Setting Page layout, per-workplace settings, Target mode, cold-start retry & Birthday dropdown** (`calendar_frontend/lib/job_setting_page.dart`, `calendar_frontend/lib/payroll_page.dart`, `calendar_frontend/lib/payroll_models.dart`, `calendar_frontend/lib/settings_page.dart`):
   - Align `JobSettingPage` top header styling with `Payroll` / `Calendar` / `Todo` (fix top blur/clipping), fix `addNewWorkPlace` bottom button layout so it is always tappable, and add loading/retry handling for Render cold-start lag (`/api/jobs`, `/api/bonuses`, `/api/user/settings`).
   - Support per-workplace settings (`Title`, `Place`, `Yearly`/`Monthly`/`Daily`/`Hourly` salary type, salary per period, transportation allowance, income tax `%`) and `Monthly & Yearly Target` mode/amount selection.
   - On `SettingsPage`, tapping the Birthday row opens a drop-down toggle to switch Birthday Age Display (`ON` / `OFF`).
   - Verify with `flutter analyze --no-fatal-infos`. Update only `NEXT_STEPS.md`.

7. **Final Documentation Sync & Physical Device Icon Check**:
   - Batch-update `README.md`, `UI_FLOW.md`, and `PROGRESS.md` once all items above are merged.
   - Verify all six launcher-icon styles on physical iOS and Android devices and close [Issue #51](https://github.com/starwars-k/ScheduleCalendar/issues/51).

## Local Quick Edits (Use VS Code Unlimited Inline Completions — 0 Credits)

- `calendar_frontend/lib/main.dart` & `EventDetailPage.dart`: Remove rectangle borders (`InputBorder.none`) from `Title` and `Memo` `TextField`s on Add/Edit Event.
- `calendar_frontend/lib/initialSetupPage.dart`: Add `"Welcome"` user greeting header and `Theme Setting` selector on Initial Settings Page.
- `calendar_frontend/lib/main.dart`: Equalize horizontal spacing across bottom navigation buttons (`Calendar`, `Todo`, `Payroll`, `Settings`).
