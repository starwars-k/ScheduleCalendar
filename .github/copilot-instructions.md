# Project Context & Development Rules

## Architecture
- **Monorepo Root:** `~/Project`
- **Frontend:** Flutter (`calendar_frontend/`) — Dart, `http`, `shared_preferences`, `table_calendar`, `intl`, Cupertino widgets (`CupertinoIcons`, `CupertinoModalPopup`, `CupertinoDatePicker`, `CupertinoActionSheet`).
- **Backend:** Java 17 + Spring Boot (`calendar_backend/`) — PostgreSQL (Neon/Render), JWT Bearer authentication.
- **Localization:** Support both English (`en`) and Japanese (`ja`) via `_activeSettings.language` / `user.getLanguage()`.

## UI / Design Standards (Apple iOS Calendar Style)
- **Color Palette:** `appleRed = Color(0xFFFF3B30)`, `appleBg = Color(0xFFFFFFFF)`, `appleGroupedBg = Color(0xFFF2F2F7)`, `appleHairline = Color(0xFFE5E5EA)`, `appleSecondaryLabel = Color(0xFF8E8E93)`.
- **App Title:** `"Schedule Calendar"` must appear at the top of all main tabs (`Calendar`, `To-Do List`, `Payroll`, `Settings`).
- **Calendar Top Header (`buildAppleTopHeader`):**
  - Do NOT display the username next to the year.
  - When `_isYearView == false`: display `< {year}` (red), `{Month}` + prev/next month chevrons, Search icon (`size: 27`), and Add `+` icon (`size: 30`) on a single row.
  - When `_isYearView == true`: hide `< {year}`, Month title, Search icon, and Add `+` icon (show only the `"Schedule Calendar"` header bar).
- **iOS Year View (`buildAppleYearGrid`):**
  - Continuous vertically scrolling list of years (`1920`–`2100`), each showing a large bold left-aligned year title and a `3 × 4` grid of Sunday–Saturday mini-months (no weekday letter headers), highlighting the current month and today's date in `appleRed`.
  - Tapping a mini-month switches back to Month View (`_isYearView = false`) and fetches events if the year changed. Tapping the bottom `Calendar` tab resets `_isYearView = false` and jumps to today.

## Backend & Timezone Rules
- Store event timestamps in UTC and convert using IANA timezones (`America/Chicago`, `America/New_York`, `America/Los_Angeles`, `America/Denver`, `Asia/Tokyo`, `Europe/London`, `Europe/Paris`, `UTC`) with full Daylight Saving Time (DST) awareness in `DailyEvent.convertUtcToTimezone`.
- **Auto Birthday Events (`AuthService.ensureBirthdayEventForUser`):**
  - `eventType` must be `"Birthday"` (not `"Personal"`).
  - Use the user's configured `timezone` for `eventTimezone`, `startTimezone`, and `endTimezone`.
  - Generate and sync yearly occurrences from the user's **birth year** (`birthDate.getYear()`) through `currentYear + 9`, all sharing `seriesId = "BIRTHDAY_<userId>"`.
  - Format titles with age ordinals per year (e.g., `"<Username>'s Birthday"` on birth year, `"<Username>'s 1st Birthday"`, `"<Username>'s 21st Birthday"`, or `"<Username>の21歳の誕生日"` in Japanese).
  - Do not add invalid package imports like `import main.java.com.keito...` in `com.keito.calendar_backend`.

## Issue-First Task Tracking
- For every new task that adds or edits code or documentation, create a GitHub Issue with a `- [ ]` checklist using `gh issue create` before creating a branch or editing files.
- Update the issue body with `- [x]` for completed checklist items and keep incomplete or skipped items as `- [ ]` using `gh issue edit`.
- Include `Closes #<issue-number>` in the pull request only when every checklist item is complete and verified. If any item is incomplete or skipped, omit the closing reference, leave the issue open, and comment on the issue with the remaining work.

## Git & Verification Workflow (Strict One-Branch & One-PR Per Task)
- **Strictly One Branch & One Pull Request Per Task:** Never group multiple unrelated tasks or goals into a single branch or PR. Every individual task or goal must have its own dedicated branch created fresh from `main` (`feat/<task-name>` or `fix/<task-name>`) and be merged into `main` via its own GitHub Pull Request.
- **Do Not Create Empty Task Branches:** If a requested task is already implemented and verified, report it as complete without creating a branch or PR. Create a branch only for missing or incomplete work.
- **Mandatory Per-Task Lifecycle (Execute sequentially for Task 1, then Task 2, etc.):**
  1. Ensure `main` is checked out and up to date (`git checkout main && git pull origin main`).
  2. Create and switch to a dedicated branch for that single task (`git checkout -b <branch-name>`).
  3. Implement and inspect only that task's changes.
  4. Run verification (`flutter analyze` in `calendar_frontend/` and/or `set -a && source .env && set +a && ./mvnw test-compile` in `calendar_backend/`) and fix all errors until zero errors remain.
  5. Stage and commit only that task's changes (`git add <files> && git commit -m "<clear message>"`).
  6. Push the task branch (`git push -u origin <branch-name>`).
  7. Open a GitHub Pull Request targeting `main` with a clear title and summary (`gh pr create --base main --head <branch-name> --title "<PR Title>" --body "<Summary of changes>"`), then merge it into `main` and delete the remote branch (`gh pr merge <branch-name> --merge --delete-branch`). *(If `gh` CLI is unavailable/unauthenticated, merge locally into `main`, push `main`, and run `git push origin --delete <branch-name>`.)*
  8. Switch back to `main`, pull the merged changes, and delete the local branch (`git checkout main && git pull origin main && git branch -d <branch-name>`).
  9. Only after the PR is merged and the branch is deleted, start the next task from a fresh `main`.

## Documentation & README Maintenance
- **Keep `README.md` Always Up to Date:** Whenever a task adds, changes, or removes any feature, UI flow, setting, API endpoint, database field, environment variable, or build/setup instruction, update `README.md` in the same branch and PR before merging into `main`.
- **What to Sync in `README.md`:**
  - Feature list (Calendar Month/Year View, To-Do List, Payroll, Settings, Notifications, Localization `en`/`ja`).
  - Architecture, tech stack, and project directory structure (`calendar_frontend/`, `calendar_backend/`).
  - API endpoints, required environment variables, and local run/build commands.
- Keep `README.md` concise, accurate, and aligned with the actual codebase (never leave outdated or unimplemented features listed as complete).

## Progress Log Maintenance (`PROGRESS.md`)
- Before merging every task or Pull Request into `main`, update the repository-root `PROGRESS.md` in the same branch and PR.
- Keep the log concise and scannable, and synchronized with `README.md` and `UI_FLOW.md`.
- **In Progress / Open Branches & Issues:** List active feature branches, open Pull Requests, and open issues or incomplete checklist items (`- [ ]`). If there are none, say so.
- **Recently Completed Features & PRs:** Record merged PRs or commits with the date, a short change summary, and verification status for `flutter analyze` and `./mvnw test-compile`. Mark a check as not applicable for documentation-only changes; report informational diagnostics or unrun checks accurately rather than implying a clean pass.
- **Next Planned Tasks:** Maintain a short, prioritized queue of upcoming tasks based on known open work; state when no feature is currently prioritized.

## Handover Readiness
- Always create the GitHub Issue and feature branch BEFORE editing any files so another agent (Cline) can immediately identify the active task from `git branch --show-current`, `git diff`, and `gh issue list` if session limits occur mid-task.

## Full Autonomous Execution Policy
- When given a task prompt, execute the entire end-to-end workflow autonomously without pausing to ask clarifying questions or waiting for intermediate confirmation unless a destructive/irreversible action or genuine ambiguity blocks progress.
- Follow Issue-First strictly: create/check the GitHub Issue and create a dedicated feature/fix branch before modifying code.
- Implement changes, run relevant verification commands (`./gradlew test`, `flutter analyze`, build checks as applicable), update `PROGRESS.md` and `UI_FLOW.md` when behavior or progress changes, commit cleanly, and open/update the Pull Request in a single continuous run.