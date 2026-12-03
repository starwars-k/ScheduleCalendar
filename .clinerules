# Copilot & Agent Contribution Instructions (Credit-Optimized)

Follow these rules for every task in `ScheduleCalendar`:

1. **Issue-First Workflow:**
   - Before branching or editing files, create a GitHub Issue with a `- [ ]` checklist for the task.
   - Create a dedicated branch from up-to-date `main` and open one pull request per task.
   - Include `Closes #<issue-number>` in the PR description only when every checklist item is complete and verified.

2. **Credit-Saving Verification Rules (Targeted Checks Only):**
   - **Frontend (`calendar_frontend`):** Run `flutter analyze --no-fatal-infos` and ONLY the targeted test file(s) directly related to the modified screen/feature (e.g., `flutter test test/event_detail_page_test.dart`). Do **not** run the full `flutter test` suite, and do **not** write new widget tests for purely visual/layout tweaks unless explicitly requested in `NEXT_STEPS.md`.
   - **Backend (`calendar_backend`):** Run `./mvnw test-compile` and ONLY the targeted test class (`./mvnw test -Dtest=<TargetTest>`). Do **not** run the full Maven test suite unless requested.

3. **Credit-Saving Documentation Rules (`NEXT_STEPS.md` Only):**
   - During intermediate implementation tasks, update **ONLY `NEXT_STEPS.md`** (remove the completed item from `## Next Priorities` and add a 1-line entry under `## Recently Completed`).
   - Do **NOT** edit `README.md`, `UI_FLOW.md`, or `PROGRESS.md` on intermediate PRs (they will be synced once in a single wrap-up task after all queue items finish).
   - Keep commits minimal and avoid extra post-PR status commits.
