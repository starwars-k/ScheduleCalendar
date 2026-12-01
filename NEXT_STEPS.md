# Next Steps

## In Progress

- **Full-page Event Details & removal of Day/Time Log label** ([Issue #64](https://github.com/starwars-k/ScheduleCalendar/issues/64)) — documentation sync, PR open, and merge into `main`.

## Recently Completed

- **Event Details full-page navigation & removal of Day/Time Log** ([Issue #64](https://github.com/starwars-k/ScheduleCalendar/issues/64)) — opened `EventDetailPage` as a full page (`MaterialPageRoute`) and removed the obsolete `"Day/Time Log"` section label.
- **Event Details header layout** ([PR #63](https://github.com/starwars-k/ScheduleCalendar/pull/63), [Issue #62](https://github.com/starwars-k/ScheduleCalendar/issues/62)) — safe-area-inset rounded sheet and centered localized title, with English/Japanese and light/dark regression tests. Focused tests and `flutter analyze --no-fatal-infos` pass; the full suite retains the unrelated `widget_test.dart` Directionality failure, and strict analysis reports 59 info-level diagnostics.
- **Event Details blank-screen fix** ([PR #61](https://github.com/starwars-k/ScheduleCalendar/pull/61), [Issue #60](https://github.com/starwars-k/ScheduleCalendar/issues/60)) — safe fallback for missing event categories and Navigator regression coverage for regular, Birthday/Holiday, Job, custom-repeat, and legacy event data. `flutter analyze --no-fatal-infos` passes with 59 info-level diagnostics; full `flutter test` retains the existing `widget_test.dart` Directionality failure.

## Next Priorities

1. Verify launcher-icon changes for all six styles on physical iOS and Android devices; update and close [Issue #51](https://github.com/starwars-k/ScheduleCalendar/issues/51) once confirmed. Web/PWA icons remain static.
2. No other feature is currently prioritized.
