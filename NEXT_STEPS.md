# Next Steps

## In Progress

- **Event Details header layout** ([PR #63](https://github.com/starwars-k/ScheduleCalendar/pull/63), [Issue #62](https://github.com/starwars-k/ScheduleCalendar/issues/62)) — rounded, safe-area-inset sheet and centered localized title implemented. Focused Event Details tests and `flutter analyze --no-fatal-infos` pass; full `flutter test` retains the unrelated `widget_test.dart` Directionality failure; strict analysis reports 59 info-level diagnostics. PR is ready to merge; no status checks are configured.

## Recently Completed

- **Event Details blank-screen fix** ([PR #61](https://github.com/starwars-k/ScheduleCalendar/pull/61), [Issue #60](https://github.com/starwars-k/ScheduleCalendar/issues/60)) — safe fallback for missing event categories and Navigator regression coverage for regular, Birthday/Holiday, Job, custom-repeat, and legacy event data. `flutter analyze --no-fatal-infos` passes with 59 info-level diagnostics; full `flutter test` retains the existing `widget_test.dart` Directionality failure.
- **Error Handling & Validation Hardening** ([PR #59](https://github.com/starwars-k/ScheduleCalendar/pull/59), [Issue #58](https://github.com/starwars-k/ScheduleCalendar/issues/58)) — localized standardized API errors, server/client validation and sanitization, and focused tests. Full Flutter tests retain the existing `widget_test.dart` Directionality failure.

## Next Priorities

1. Verify launcher-icon changes for all six styles on physical iOS and Android devices; update and close [Issue #51](https://github.com/starwars-k/ScheduleCalendar/issues/51) once confirmed. Web/PWA icons remain static.
2. No other feature is currently prioritized.
