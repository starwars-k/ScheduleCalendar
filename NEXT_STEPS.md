# Next Steps

## Recently Completed
 
- **Fix failed Flutter web deployment build** — corrected invalid Dart parameter syntax and removed an out-of-scope return that blocked compilation.

- **Refine Add / Edit Event Page UI & Job shift controls** ([Issue #82](https://github.com/starwars-k/ScheduleCalendar/issues/82)) — limit Job shifts to registered workplaces or unlinked shifts, add named allowance entries and earnings preview, and support multiple sorted notifications; Flutter and Maven checks unavailable in this environment.

- **Fix Job Setting Page layout, per-workplace settings, Target mode, cold-start retry & Birthday dropdown** ([Issue #84](https://github.com/starwars-k/ScheduleCalendar/issues/84)) — fixed header/add-workplace access, added per-workplace income tax and monthly/yearly target settings, cold-start retries, and birthday-age controls; backend targeted tests pass (Flutter analysis unavailable: SDK not installed).

- **Refine `EventDetailPage` & Day Timeline navigation** ([Issue #80](https://github.com/starwars-k/ScheduleCalendar/issues/80)) — compacted the timeline preview, added return navigation and a read-only Job summary, and enabled unlimited persisted event notifications.

- **Refine To-Do List Page segments, due-date grouping, inline picker & notifications** ([Issue #83](https://github.com/starwars-k/ScheduleCalendar/issues/83)) — removed All, added Active due-date groups and an inline Apple date picker, and replaced Reminder controls with a Calendar-style notification offset. Flutter analysis remains unverified because the SDK is unavailable in this environment.

- **Fix `Forgot Password` email delivery** ([Issue #78](https://github.com/starwars-k/ScheduleCalendar/issues/78)) — normalize provider configuration, fall back from Resend failures to configured SMTP, and cover provider/error paths with targeted auth tests.

- **Local UI quick edits (initial setup, event inputs, bottom nav)** — added localized Welcome greeting and Theme Setting to `initialSetupPage.dart`, removed rectangle borders from event Title/Memo fields, and equalized bottom navigation spacing.

- **Harden `User` entity & response data isolation** ([PR #77](https://github.com/starwars-k/ScheduleCalendar/pull/77), [Issue #76](https://github.com/starwars-k/ScheduleCalendar/issues/76)) — added `@JsonIgnore` on `User.getPasswordHash()` and verified zero `DailyEvent`, `TodoItem`, `Job`, or `BonusPay` leakage in `User` builders and auth/settings JSON payloads (33 backend tests passed).
- **Delete Account keyboard-safe confirmation** ([PR #75](https://github.com/starwars-k/ScheduleCalendar/pull/75), [Issue #74](https://github.com/starwars-k/ScheduleCalendar/issues/74)) — set 16px password input, scrollable keyboard-inset dialog, and device-width web viewport without disabling zoom.
- **Login page language toggle vertical spacing** ([PR #73](https://github.com/starwars-k/ScheduleCalendar/pull/73), [Issue #71](https://github.com/starwars-k/ScheduleCalendar/issues/71)) — moved `日本語 / English` toggle to `top: 52, right: 20`.

## Next Priorities (Copilot Cloud Agent Queue — 1 PR per Screen/Domain)

3. **Refine Calendar Page search, timezone, delete toast, fixed height & inline date picker** (`calendar_frontend/lib/main.dart`):
   - Support searching events by Title or Event Type using pull-down & pop-up button UI for Type selection.
   - Set `"Welcome Calendar Event"` timezone to the user's selected timezone.
   - Show a small Toast / SnackBar notification when an event is deleted (matching Todo deletion).
   - Lock calendar height so scrolling the boundary between the calendar and event list does not resize the calendar, and refine Apple Year Calendar / inline date picker layout.
   - Verify with `flutter analyze --no-fatal-infos`. Update only `NEXT_STEPS.md`.

7. **Final Documentation Sync & Physical Device Icon Check**:
   - Batch-update `README.md`, `UI_FLOW.md`, and `PROGRESS.md` once all items above are merged.
   - Verify all six launcher-icon styles on physical iOS and Android devices and close [Issue #51](https://github.com/starwars-k/ScheduleCalendar/issues/51).
