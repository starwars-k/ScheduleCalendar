# Project Progress

Last updated: 2026-11-30

## In Progress / Open Branches & Issues

- **Current task:** `refactor/plain-inquiry-content-triage` for [Issue #37](https://github.com/starwars-k/ScheduleCalendar/issues/37); the existing inquiry implementation is verified, and [PR #38](https://github.com/starwars-k/ScheduleCalendar/pull/38) corrects the progress snapshot.
- **Open Pull Requests:** [PR #38](https://github.com/starwars-k/ScheduleCalendar/pull/38), closing Issue #37 on merge.
- The example branch `feat/settings-inquiry-copilot-trigger` is already merged as [PR #28](https://github.com/starwars-k/ScheduleCalendar/pull/28), not open work.
- **Remote branch refs without open PRs:** `origin/feat/apple-year-date-picker` and `origin/fix/birthday-event-type-timezone` have no commits ahead of `main`; they appear stale and need review before cleanup.
- **Open issues with unchecked checklists, although implementation has merged:**
  - [Issue #22](https://github.com/starwars-k/ScheduleCalendar/issues/22) — Issue-First rules; implemented in [PR #34](https://github.com/starwars-k/ScheduleCalendar/pull/34).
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

## Next Planned Tasks

1. Reconcile open issues [#22](https://github.com/starwars-k/ScheduleCalendar/issues/22)–[#25](https://github.com/starwars-k/ScheduleCalendar/issues/25): update their checklists and close them where the merged PRs satisfy the requirements.
2. Review the two stale remote branch refs listed above and remove them if confirmed unnecessary.
3. No new product feature is prioritized until one is selected.
