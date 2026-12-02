cat << 'EOF' > NEXT_STEPS.md
# Next Steps

## In Progress

- **Inline timeline preview card on Event Details** ([Issue #67](https://github.com/starwars-k/ScheduleCalendar/issues/67)) — documentation sync and verification.

## Recently Completed

- **Login page language toggle vertical spacing** ([PR #73](https://github.com/starwars-k/ScheduleCalendar/pull/73), [Issue #71](https://github.com/starwars-k/ScheduleCalendar/issues/71)) — moved the `日本語 / English` toggle down to `top: 52, right: 20` on `LoginPage` so it sits comfortably below the top edge on both Web and mobile viewports, with widget coordinate regression coverage.
- **Inline timeline preview card on Event Details** ([Issue #67](https://github.com/starwars-k/ScheduleCalendar/issues/67)) — replaced the standalone "View Day Timeline" button with a tappable inline ±1h timeline preview card supporting midnight clamping, overnight events, `isAllDay`, zero-duration events, all 6 themes, and `en`/`ja`.
- **Event Details full-page navigation & removal of Day/Time Log** ([Issue #64](https://github.com/starwars-k/ScheduleCalendar/issues/64)) — opened `EventDetailPage` as a full page (`MaterialPageRoute`) and removed the obsolete `"Day/Time Log"` section label.
- **Event Details header layout** ([PR #63](https://github.com/starwars-k/ScheduleCalendar/pull/63), [Issue #62](https://github.com/starwars-k/ScheduleCalendar/issues/62)) — safe-area-inset rounded sheet and centered localized title, with English/Japanese and light/dark regression tests. Focused tests and `flutter analyze --no-fatal-infos` pass; the full suite retains the unrelated `widget_test.dart` Directionality failure, and strict analysis reports 59 info-level diagnostics.
- **Event Details blank-screen fix** ([PR #61](https://github.com/starwars-k/ScheduleCalendar/pull/61), [Issue #60](https://github.com/starwars-k/ScheduleCalendar/issues/60)) — safe fallback for missing event categories and Navigator regression coverage for regular, Birthday/Holiday, Job, custom-repeat, and legacy event data. `flutter analyze --no-fatal-infos` passes with 59 info-level diagnostics; full `flutter test` retains the existing `widget_test.dart` Directionality failure.

## Next Priorities

1. **Refine `EventDetailPage` layout, compact timeline preview, Timeline View back button, and multiple notifications** (`calendar_frontend/lib/EventDetailPage.dart`, `calendar_frontend/lib/main.dart`, and backend event model/API if needed):
   - **Keep existing sections unchanged:** Keep `Title`, `Schedule`, `Event Type`, `Memo`, and `Delete Event` in their current order, layout, and behavior.
   - **Compact Timeline Preview (`Event Start – Event End` only):**
     - Remove the `"Timeline View"` header text and `"(±1h window)"` / `"(+1時間枠)"` caption text from the inline timeline preview card on `EventDetailPage`.
     - Display only the `Event Start – Event End` time range inside the preview card while preserving tap navigation (`ValueKey('event-detail-view-timeline')`) to the full Day Timeline view, all 6 themes, and `en`/`ja` localization.
   - **Top-left Back Button on Timeline View:**
     - Add a top-left back button on the full Day Timeline view when opened from `EventDetailPage` so users can navigate directly back to `EventDetailPage`.
   - **Multiple Notifications on `EventDetailPage`:**
     - Allow adding multiple notification reminders stacked vertically below the `Notification` row (e.g., an `+ Add Notification` / `+ 通知を追加` button supporting individual timing selection and deletion), persisted across frontend and backend event updates.
   - **Tests & Documentation Sync:** Update `calendar_frontend/test/event_detail_page_test.dart` (and backend tests if notification payload fields change), run `flutter analyze --no-fatal-infos` and `flutter test`, and update `README.md`, `UI_FLOW.md`, `PROGRESS.md`, and `NEXT_STEPS.md`.
2. Verify launcher-icon changes for all six styles on physical iOS and Android devices; update and close [Issue #51](https://github.com/starwars-k/ScheduleCalendar/issues/51) once confirmed. Web/PWA icons remain static.
EOF
git add NEXT_STEPS.md && git commit -m "docs: update NEXT_STEPS with EventDetailPage tasks and PR #73" && git push origin main