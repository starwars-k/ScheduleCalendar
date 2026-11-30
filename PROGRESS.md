# Project Progress

Last updated: 2026-11-30

## In Progress / Open Branches & Issues

- **Current task:** `feat/workspace-reorg-and-owner-app` (Issue #25 reconciliation; Issue #25 is fully implemented via PR #21).
- **Open Pull Requests:** [PR #44](https://github.com/starwars-k/ScheduleCalendar/pull/44), closing Issue #43 on merge.
- - **Open issues with unchecked checklists, although implementation has merged:**
  - [Issue #22](https://github.com/starwars-k/ScheduleCalendar/issues/22) — Issue-First rules; implemented in [PR #34](https://github.com/starwars-k/ScheduleCalendar/pull/34) and closed.
  - [Issue #23](https://github.com/starwars-k/ScheduleCalendar/issues/23) — Job Settings; implemented in [PR #19](https://github.com/starwars-k/ScheduleCalendar/pull/19).
  - [Issue #24](https://github.com/starwars-k/ScheduleCalendar/issues/24) — Payroll circle dashboard; implemented in [PR #20](https://github.com/starwars-k/ScheduleCalendar/pull/20).
  - [Issue #25](https://github.com/starwars-k/ScheduleCalendar/issues/25) — Calendar shift payroll details; implemented in [PR #21](https://github.com/starwars-k/ScheduleCalendar/pull/21).

## Recently Completed Features & PRs

| Date | PR / commits | Summary | Verification |
| --- | --- | --- | --- |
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


## Workspace Structure & Owner App
- **`Project/ScheduleCalendar/`**: Contains `calendar_frontend` (Flutter) and `calendar_backend` (Spring Boot).
- **`Project/Owner/`**: Minimal Owner dashboard web app featuring:
  - Inquiry viewer for customer submissions from ScheduleCalendar.
  - Version selector `DropDownButton` tracking historical merges into `main` (PR #45, #42, #40, #34, #20).
  - Inquiry auto-edit condition controls (target category, min character length, exclusion keywords) with a validate and save check mark button (`✓`) and visual feedback.

## Next Planned Tasks

1. Merge user data isolation hardening PR for [Issue #45](https://github.com/starwars-k/ScheduleCalendar/issues/45).
2. Reconcile open issues [#22](https://github.com/starwars-k/ScheduleCalendar/issues/22)–[#25](https://github.com/starwars-k/ScheduleCalendar/issues/25) and review the stale remote branch refs listed above.

