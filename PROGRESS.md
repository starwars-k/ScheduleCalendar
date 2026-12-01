# Project Progress

Last updated: 2026-12-01

## In Progress / Open Branches & Issues

- **Active branches:** `fix/event-detail-full-page-and-remove-day-time-log`
- **Open Pull Requests:** None.
- **Open issues:**
  - [Issue #51](https://github.com/starwars-k/ScheduleCalendar/issues/51) — Curated themes and app icons; code, assets, fallback, and focused tests are verified. Physical iOS/Android launcher-icon runtime verification remains.
  - [Issue #64](https://github.com/starwars-k/ScheduleCalendar/issues/64) — Present Event Details as a full page and remove "Day/Time Log" label.

## Recently Completed Features & PRs

| Date | PR / commits | Summary | Verification |
| --- | --- | --- | --- |
| 2026-12-01 | [Issue #64](https://github.com/starwars-k/ScheduleCalendar/issues/64) | Presented `EventDetailPage` as a full page (`MaterialPageRoute`) and removed the obsolete `"Day/Time Log"` section label. | Focused tests and analyzer pass. |

| 2026-12-01 | [PR #63](https://github.com/starwars-k/ScheduleCalendar/pull/63) | Presented Event Details in a rounded safe-area sheet with a centered localized header; added geometry, theme, and language regression coverage. Closes [Issue #62](https://github.com/starwars-k/ScheduleCalendar/issues/62). | Focused Event Details tests and `flutter analyze --no-fatal-infos` pass. Strict `flutter analyze` reports 59 info-level diagnostics. Full `flutter test` has the existing unrelated `widget_test.dart` Directionality failure (26 tests passed, 1 failed). Backend compile is not applicable. |
| 2026-11-30 | [PR #61](https://github.com/starwars-k/ScheduleCalendar/pull/61) | Prevented Event Details from failing on missing event types; added full-Navigator coverage for regular, Birthday/Holiday, Job, custom-repeat, unknown-timezone, and legacy metadata cases. Closes [Issue #60](https://github.com/starwars-k/ScheduleCalendar/issues/60). | Focused EventDetailPage tests pass. `flutter analyze --no-fatal-infos` passes with 59 info-level diagnostics; strict `flutter analyze` reports those infos. Full `flutter test` retains the unrelated `widget_test.dart` Directionality failure. Backend compile is not applicable. |
| 2026-11-30 | [PR #59](https://github.com/starwars-k/ScheduleCalendar/pull/59) | Standardized localized REST errors and hardened backend/frontend input sanitization and limits; added focused tests and documented limits/error payloads. Closes [Issue #58](https://github.com/starwars-k/ScheduleCalendar/issues/58). | Backend `./mvnw test-compile` and 11 focused tests passed. Flutter `--no-fatal-infos` passed; strict analysis has 59 existing info notices. Full `flutter test` passes new tests but retains the existing `widget_test.dart` Directionality failure. |
| 2026-11-30 | [Issue #25](https://github.com/starwars-k/ScheduleCalendar/issues/25) | Verified and closed the stale checklist for Calendar job-shift payroll details already implemented in [PR #21](https://github.com/starwars-k/ScheduleCalendar/pull/21). | Focused Flutter event-model, payroll, and Event Details tests passed; `flutter analyze --no-fatal-infos` passed with 58 info notices; backend `./mvnw test-compile` passed. Full `flutter test` retains an unrelated existing `widget_test.dart` failure (missing `Directionality`). |
| 2026-11-30 | [PR #54](https://github.com/starwars-k/ScheduleCalendar/pull/54) | Added custom interval recurrence with Apple-style month/day multi-select sheets; limited Timeline View entry to Event Details and removed Month/Day header buttons; added curated app themes and Settings app-icon selection. | Focused theme/icon tests passed. `flutter analyze` reports 58 info-level notices and no errors or warnings; full `flutter test` has an unrelated `widget_test.dart` failure (missing `Directionality`). Backend compile is not applicable to these frontend changes. Native runtime icon verification remains pending a device/build host. |
| 2026-11-29 | `ae3f593`, `3e3947f`, `69a30b0` | Apple Calendar Month/Year views, Year View header behavior, and hybrid time picker. | Flutter analysis had no errors; strict analysis reported existing diagnostics, while the non-fatal analysis run passed. Backend `./mvnw test-compile` passed. |
| 2026-11-26 | [PR #10](https://github.com/starwars-k/ScheduleCalendar/pull/10) | To-Do List with task filters, sorting, editing, and Calendar synchronization. | Flutter analysis had no errors; existing info-level notices require non-fatal analysis flags. Backend compile passed in the recorded project verification. |
| 2026-11-30 | [PR #16](https://github.com/starwars-k/ScheduleCalendar/pull/16)–[PR #21](https://github.com/starwars-k/ScheduleCalendar/pull/21) | Job profiles and bonuses, Calendar job shifts, Job Settings, circular Payroll dashboard, and shift-based payroll details. | Backend `./mvnw test-compile` passed. Flutter analysis found no errors or warnings; existing info-level notices remain and the non-fatal run passed. |
| 2026-11-30 | [PR #28](https://github.com/starwars-k/ScheduleCalendar/pull/28), [PR #30](https://github.com/starwars-k/ScheduleCalendar/pull/30), and [PR #32](https://github.com/starwars-k/ScheduleCalendar/pull/32) | Settings inquiry form, content-based backend triage, and user-safe submission response. | `./mvnw test-compile` passed; all 5 focused inquiry tests passed. Strict Flutter analysis exits nonzero for 47 info-level diagnostics; `flutter analyze --no-fatal-infos` passes with no errors or warnings. |
| 2026-11-30 | [PR #34](https://github.com/starwars-k/ScheduleCalendar/pull/34) | Synced README/UI flows and added Issue-First workflow documentation. | `git diff --check` and local README link checks passed; app analysis and backend compilation were not applicable to this documentation-only change. |
| 2026-11-30 | [PR #36](https://github.com/starwars-k/ScheduleCalendar/pull/36) | Added the progress log maintenance rule, initial progress snapshot, and README link. | Documentation whitespace and link checks passed; app analysis and backend compilation were not applicable to this documentation-only change. |
| 2026-11-30 | [PR #38](https://github.com/starwars-k/ScheduleCalendar/pull/38) | Corrected the progress snapshot after verifying the inquiry implementation already merged. | Backend compile and focused inquiry tests passed; strict Flutter analysis reported existing info-level diagnostics, and `--no-fatal-infos` passed. |
| 2026-11-30 | [PR #40](https://github.com/starwars-k/ScheduleCalendar/pull/40) | Added per-shift salary for unlinked jobs and simplified Payroll period controls and worked-hour totals. | Backend `./mvnw test-compile` and focused Flutter tests passed. Strict Flutter analysis reported baseline info-level diagnostics; `--no-fatal-infos` passed. |
| 2026-11-30 | [PR #42](https://github.com/starwars-k/ScheduleCalendar/pull/42) | Added custom weekday recurrence and the 24-hour Calendar Day timeline. | Focused Flutter model tests and backend recurrence tests passed; `flutter analyze --no-fatal-infos` and `./mvnw test-compile` passed. |
| 2026-11-30 | Issue #45 | Hardened user data isolation and ownership checks for all user endpoints and entity endpoints. | `./mvnw test -Dtest=UserDataIsolationTest...` passed. `flutter analyze --no-fatal-infos` passed. |

## Next Planned Tasks

1. Verify launcher-icon changes for all six styles on physical iOS and Android devices, then close [Issue #51](https://github.com/starwars-k/ScheduleCalendar/issues/51) if confirmed.
2. No other feature is currently prioritized.

