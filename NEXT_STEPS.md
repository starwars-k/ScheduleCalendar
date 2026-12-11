- [ ] Implement Trial Mode integration and fix analyzer errors in `calendar_frontend/lib/trial_mode_service.dart`

# Next Steps

## Recently Completed

- **Implement iOS PWA Web Push notifications** ([Issue #140](https://github.com/starwars-k/ScheduleCalendar/issues/140)) — added service-worker subscriptions, VAPID push delivery, and scheduled event reminders; backend targeted tests pass and Flutter checks remain unverified because the SDK is unavailable.

- **Add five app color themes** ([Issue #138](https://github.com/starwars-k/ScheduleCalendar/issues/138)) — added Blue, Indigo, Coral, Lavender, and Amber to the theme palette and localized Settings selector while preserving the existing app icon choices and local persistence.

- **Remove legacy Owner Settings condition and AI rule builder** ([Issue #125](https://github.com/starwars-k/ScheduleCalendar/issues/125)) — cleaned up remaining legacy references, updated test field assertions for monthly and yearly payroll targets, and configured test H2 datasource so all 57 backend tests pass.

- **Fix `event_model_test.dart` nested `test()` call** — closed the previous `test(...)` block correctly before `test('round-trips named shift allowance entries', ...)` and verified all unit tests pass.

## Next Priorities (Copilot Cloud Agent Queue — 1 PR per Screen/Domain)

- **Implement inquiry auto-fix pipeline and manual resolution tracking** ([Issue #123](https://github.com/starwars-k/ScheduleCalendar/issues/123)) — enable actionable performance/UI triage, dispatch Copilot assignment, sync live pipeline status, and add owner-controlled Unupdated-to-Updated tracking; all 58 backend tests pass.

- **Make Copilot issue assignment reliable and manually testable** ([Issue #121](https://github.com/starwars-k/ScheduleCalendar/issues/121)) — add manual dispatch, simplify label/assignee checks, and use a GraphQL fallback for Copilot assignment.

- **Use dedicated token to assign Copilot to inquiry issues** ([Issue #119](https://github.com/starwars-k/ScheduleCalendar/issues/119)) — consolidate the duplicate issue-assignment workflow and require `COPILOT_ASSIGN_TOKEN` for `gh issue edit`.

- **Assign Copilot on `copilot-auto-update` label** ([Issue #116](https://github.com/starwars-k/ScheduleCalendar/issues/116)) — assign the Copilot coding agent to labeled issues and keep draft PRs out of the auto-merge workflow until they are ready and the web build passes.

- **Fix Owner stats and inquiry persistence compilation** ([Issue #114](https://github.com/starwars-k/ScheduleCalendar/issues/114)) — add the missing Jackson `JsonNode` import and explicitly type mocked HTTP responses; backend test compilation and all 52 tests excluding the Neon-dependent context test pass.

- **Fix Owner user statistics and persist inquiries** ([Issue #112](https://github.com/starwars-k/ScheduleCalendar/issues/112)) — count real `users` rows and include earlier signups, persist inquiries in PostgreSQL before GitHub submission, and merge saved records with live user-inquiry issues.

- **Fix Owner bean wiring and triage settings initialization** ([Issue #109](https://github.com/starwars-k/ScheduleCalendar/issues/109)) — explicitly select Spring constructors and initialize PostgreSQL triage settings idempotently.

- **Implement owner admin API and triage settings** ([Issue #107](https://github.com/starwars-k/ScheduleCalendar/issues/107)) — added owner-token-protected stats, inquiry approval, and persistent triage settings; 47 backend tests pass, while the database-context test requires Neon datasource configuration.

- **Add To-Do completion undo toast** ([Issue #99](https://github.com/starwars-k/ScheduleCalendar/issues/99)) — show a localized bottom notification after completion with a Cancel action that reverts the task.

- **Update To-Do due-date groups to Due, Tomorrow, Later** ([Issue #95](https://github.com/starwars-k/ScheduleCalendar/issues/95)) — group overdue and due-today tasks under localized Due/期限 before Tomorrow and Later.

- **Replace modal date pickers with inline Apple-style calendar** ([Issue #97](https://github.com/starwars-k/ScheduleCalendar/issues/97)) — added expandable, localized calendar grids across event, To-Do, Bonus Pay, and birthday forms with theme-aware styling and date bounds; Flutter build verification remains pending because the SDK is unavailable in this environment.


- **Final Documentation Sync** ([Issue #91](https://github.com/starwars-k/ScheduleCalendar/issues/91)) — synchronized `README.md`, `UI_FLOW.md`, and `PROGRESS.md` with the merged app behavior and current project status; physical-device verification of all six launcher-icon styles remains unconfirmed.

- **Refine Calendar Page search, timezone, delete toast, fixed height & inline date picker** ([Issue #89](https://github.com/starwars-k/ScheduleCalendar/issues/89)) — fixed month-grid height, aligned the inline date-picker range with Year View, and returned search selections to the month agenda; existing title/type search, welcome-event timezone sync, and deletion SnackBar cover the other requested behaviors. Flutter checks remain unverified because the SDK is unavailable.

- **Fix failed Flutter web deployment build** — corrected invalid Dart parameter syntax and removed an out-of-scope return that blocked compilation.

- **Refine Add / Edit Event Page UI & Job shift controls** ([Issue #82](https://github.com/starwars-k/ScheduleCalendar/issues/82)) — limit Job shifts to registered workplaces or unlinked shifts, add named allowance entries and earnings preview, and support multiple sorted notifications; Flutter and Maven checks unavailable in this environment.

- **Fix Job Setting Page layout, per-workplace settings, Target mode, cold-start retry & Birthday dropdown** ([Issue #84](https://github.com/starwars-k/ScheduleCalendar/issues/84)) — fixed header/add-workplace access, added per-workplace income tax and monthly/yearly target settings, cold-start retries, and the ON/OFF Birthday Age Display selector; backend targeted tests pass (Flutter analysis unavailable: SDK not installed).

- **Refine `EventDetailPage` & Day Timeline navigation** ([Issue #80](https://github.com/starwars-k/ScheduleCalendar/issues/80)) — compacted the timeline preview, added return navigation and a read-only Job summary, and enabled unlimited persisted event notifications.

- **Refine To-Do List Page segments, due-date grouping, inline picker & notifications** ([Issue #83](https://github.com/starwars-k/ScheduleCalendar/issues/83)) — removed All, added Active due-date groups and an inline Apple date picker, and replaced Reminder controls with a Calendar-style notification offset. Flutter analysis remains unverified because the SDK is unavailable in this environment.

- **Fix `Forgot Password` email delivery** ([Issue #78](https://github.com/starwars-k/ScheduleCalendar/issues/78)) — normalize provider configuration, fall back from Resend failures to configured SMTP, and cover provider/error paths with targeted auth tests.

- **Local UI quick edits (initial setup, event inputs, bottom nav)** — added localized Welcome greeting and Theme Setting to `initialSetupPage.dart`, removed rectangle borders from event Title/Memo fields, and equalized bottom navigation spacing.

- **Harden `User` entity & response data isolation** ([PR #77](https://github.com/starwars-k/ScheduleCalendar/pull/77), [Issue #76](https://github.com/starwars-k/ScheduleCalendar/issues/76)) — added `@JsonIgnore` on `User.getPasswordHash()` and verified zero `DailyEvent`, `TodoItem`, `Job`, or `BonusPay` leakage in `User` builders and auth/settings JSON payloads (33 backend tests passed).
- **Delete Account keyboard-safe confirmation** ([PR #75](https://github.com/starwars-k/ScheduleCalendar/pull/75), [Issue #74](https://github.com/starwars-k/ScheduleCalendar/issues/74)) — set 16px password input, scrollable keyboard-inset dialog, and device-width web viewport without disabling zoom.
- **Login page language toggle vertical spacing** ([PR #73](https://github.com/starwars-k/ScheduleCalendar/pull/73), [Issue #71](https://github.com/starwars-k/ScheduleCalendar/issues/71)) — moved `日本語 / English` toggle to `top: 52, right: 20`.

## Next Priorities (Copilot Cloud Agent Queue — 1 PR per Screen/Domain)

7. **Physical Device Launcher-Icon Verification**: Verify all six launcher-icon styles on physical iOS and Android devices. Runtime verification remains unconfirmed, and [Issue #51](https://github.com/starwars-k/ScheduleCalendar/issues/51) is already closed.
