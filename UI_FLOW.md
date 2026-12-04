# UI Flow

## Main Navigation

The authenticated app opens on the Calendar tab. The bottom navigation bar displays equally spaced buttons for Calendar, optional To-Do List, optional Payroll, and Settings. The `Schedule Calendar` app title remains consistently formatted at the top of each main tab without header clipping or blur.

## Calendar

1. Month View shows the year control, month title and previous/next arrows, Search, and Add on one row. The calendar keeps a fixed height when scrolling the boundary between the calendar grid and the selected-day event agenda below it. Tapping a month date selects that date and updates the agenda without opening the daily timeline. The year control opens Year View; when Year View is active, only the app header remains above the calendar.
2. Year View is a continuous vertical list from 1920 through 2100 with inline Apple-style date picker layout adjustments. Each year has a large, left-aligned title and a 3 × 4 grid of Sunday–Saturday mini-months without weekday labels. The current month and today's date are highlighted in red.
3. Tapping a mini-month exits Year View and opens that month, fetching events when the selected year changes. Tapping the bottom Calendar tab exits Year/Timeline View and returns to today.
4. Search filters events by Title or Event Type using Apple-style pull-down and pop-up button controls for Type selection.
5. Add opens the New Event or Add Job Shift actions. Event creation and editing use Apple-style sheets with a centered page title, borderless `Title` and `Memo` input fields, and date fields that expand a localized Apple-style calendar grid in place. The grid has month navigation, distinct today and selected-day indicators, and date bounds where applicable. Time fields use the hybrid time picker for 24-hour entry or `:00`, `:15`, `:30`, and `:45` presets.
6. Event details open in a full-page navigation view (`EventDetailPage`), with the localized header title centered between the navigation actions. The page displays:
   - `Title`, `Schedule` (with independent start/end timezones), and `Event Type`.
   - A compact tappable timeline preview card displaying only the `Event Start – Event End` time range (without `"Timeline View"` or `"(±1h window)"` labels). Tapping the preview opens the full 24-hour daily timeline, which includes a top-left back button to return directly to `EventDetailPage`.
   - When `eventType` is `Job`, a read-only **Job** section displaying Workplace, Salary, Break Time, Transportation & Allowances, and Estimated Earnings for that day (job shift parameters are edited only on the Edit Event page).
   - **Notifications**, supporting unlimited reminders: configuring a notification time automatically appends a new empty slot below it, and configured notifications are sorted top-to-bottom from closest to the event start time.
   - `Memo` and `Delete Event` (deleting an event displays a small confirmation toast/snackbar matching To-Do deletion).
7. Event Repeat is strictly read-only on Event Details and editable on Create/Edit. When Repeat is enabled, Apple-style pop-up buttons configure Repeat Type (`Daily`, `Weekly`, `Biweekly`, `Monthly`, `Yearly`, and Custom), `Repeat End ON/OFF`, and `Repeat End Date` via the inline calendar. Changing an event's start time preserves its prior duration.
8. Public holidays auto-update based on the selected timezone, and the initial `"Welcome Calendar Event"` uses the user's selected timezone. Saving a birthday in the profile creates yearly all-day Birthday events from the birth year through the current year plus nine.

## Calendar Job Associations

1. Tap the Calendar header's **+** button and choose **Add Job Shift**, or set `Event Type` to `Job` on the Add/Edit Event page.
2. On the Add/Edit Event page, `workPlace` selection lists registered workplaces plus single/unlinked shift (`単発`); adding a new workplace is performed in **Job Settings** rather than inline during event creation.
3. A job shift supports Break Time (`休憩時間`), an item-by-item Allowance builder (adding custom allowance entries one by one with name and amount), and a calculated Total Shift Earnings (`合計給与`) preview, alongside event notifications.
4. When no saved workplace is linked (`単発` / unlinked shift), enter a custom Shift Salary for that event.
5. Saving refreshes Calendar data. Payroll uses the linked workplace and shift details to calculate worked hours and earnings.

## To-Do List

1. Enable or disable this optional tab during initial setup or in Settings.
2. The list opens on **Active** (leftmost) and offers **Active**, **Favorite**, and **Completed** segments only. The sort action switches between Due Date and Title (A–Z).

3. Inside **Active**, sorting by Due Date groups and orders tasks top-to-bottom into **Due** (overdue and due today; **期限** in Japanese), **Tomorrow** (**明日**), and **Later** (**それ以降**).
4. Apple-style modals and inline layout Date Pickers create and edit task title, description, category, priority, due date/time, unified **Notification** settings (replacing separate Reminders), and favorite state.

3. Inside **Active**, sorting by Due Date groups and orders tasks top-to-bottom into **Today**, **Tomorrow**, and **Later** (`それ以降`).
4. Apple-style sheets create and edit task title, description, category, priority, due date/time, unified **Notification** settings (replacing separate Reminders), and favorite state. Tapping the due-date field expands the localized calendar grid directly in the form.

5. Deleting a task uses a confirmation dialog unified with the Delete Event confirmation UI. Tasks can be completed or favorited from the list and linked to calendar events (`isTodo`, `linkedEventId`).

## Payroll

1. Open **Payroll** and choose **Yearly** or **Monthly** with the segmented control (no Daily tab). Use the period arrows to navigate; tapping the Payroll tab resets the selected date to today.
2. The circular summary shows the selected period Target, earned-to-date amount, worked hours, and estimated pay.
3. Use **Gross / withTax** to switch between gross amounts and take-home estimates after deductions and the saved tax rate. **View Breakdown** itemizes base pay, transportation, shift allowances, bonus pay, deductions, and tax.
4. **Pay By Job** lists per-job worked hours, estimated pay, and earned-to-date amounts by Job Title, followed by a total row. Hourly shifts use hours after unpaid breaks, daily jobs count distinct worked dates, and salary profiles use their configured base rate.
5. **Add New Job** and **Add Bonus Pay** (with Workplace, amount, details, and an inline expandable date calendar) remain available below the dashboard.
6. Tap the Payroll gear to open **Job Settings** (styled with the same clean top header layout as Payroll, Calendar, and To-Do). Manage each Workplace (`Title`, `Place`, `Yearly`/`Monthly`/`Daily`/`Hourly` salary type, salary per period, transportation allowance, and income tax percentage), all bonus records, and the **Monthly & Yearly Target** setting (choosing monthly or yearly target mode and amount).
7. The default tax rate and target follow currency (`10.21%` and `¥50,000` for JPY; `0%` and `$1,000` for USD). Custom settings are saved to the authenticated user profile. Unlinked Job shifts use their individual Shift Salary. A zero-salary shift remains visible but does not add its duration to worked hours.

## Settings & Account

1. Initial setup displays a `"Welcome"` user greeting and configures **Language**, **Timezone**, **Todo List**, **Payroll**, and **Theme Setting** (with Todo List, Payroll, notifications, and Birthday Age Display enabled by default).
2. Settings provides profile and account controls (`Username`, `Email`), **Birthday** (tapping the Birthday row opens Birthday Age Display `ON` / `OFF`; setting a birthday expands an inline calendar), **Language** (`en`/`ja`), **Timezone**, optional **Todo List** and **Payroll** toggles, **Currency** (`$` or `¥`, shown when Payroll is ON), and **Notification** preferences.
3. Choose `System`, `White`, `Black`, `Slate`, `Sand`, or `Green` in **Theme Setting**. The device-local selection applies across the app immediately; `System` follows the device appearance.
4. Choose `Classic`, `White`, `Black`, `Slate`, `Sand`, or `Green` in **App Icon Setting**. iOS and Android switch to the matching installed icon; web/PWA icons stay static and show an unsupported-platform notice. Physical-device verification of all six styles remains outstanding.
5. Account actions include changing the password, requesting an email-delivered password reset code, logging out with confirmation, and permanently deleting the account. The Delete Account password dialog is scrollable and stays centered above keyboard insets; its `>= 16px` input prevents mobile browser auto-zoom. The web viewport uses device width and initial scale without disabling user zoom. Auth and settings JSON responses contain only account/profile/preferences fields; event, To-Do, Job, and payroll records are returned only by their own APIs.
6. Contact the app team through the bilingual **Contact & Feedback / お問い合わせ・ご要望** form. Choose UI / Design Improvement, Bug Report, Feature Request, or General Inquiry, then provide a subject and details.
7. Submission shows a standard confirmation. GitHub issue creation and content-based Copilot/owner triage happen silently on the authenticated backend; the form and API response do not expose issue identifiers or internal triage details.

## Inquiry Triage (Internal)

1. The Owner Settings API exposes only `autoUpdateEnabled` (default `true`). When it is `false`, every new inquiry receives `user-inquiry`, `needs-owner-approval`, and `Unupdated`.
2. With automatic updates enabled, fixed backend rules route clear bugs, targeted performance improvements (including “Todo page too slow”), and minor UI improvements to `copilot-auto-update`. Database schema, authentication/security, billing/payment, and ambiguous requests require owner approval.
3. Eligible issues receive `user-inquiry` and `copilot-auto-update`; the backend dispatches `assign-copilot-on-label.yml` with `workflow_dispatch`. Other submissions receive `user-inquiry`, `needs-owner-approval`, and `Unupdated` and remain open for owner review.