# UI Flow - ScheduleCalendar & Owner App

## ScheduleCalendar UI Flow
- **Dashboard**: Yearly, Monthly, and Daily calendar views with circular payroll take-home indicators and shift details.
- **Job Settings & Shifts**: Configure rates, breaks, transport, allowances, and deductions per job.
- **Inquiry Form**: User support submissions with automatic triage.

## Owner App UI Flow
- **Inquiry Dashboard**: View customer inquiries, status badges, submission timestamps, and resolution toggles.
- **Version / Merge Selector**: `DropDownButton` to inspect historical merges into `main` (PR #45 down to PR #20).
- **Auto-Edit Conditions**: Configure auto-edit rules (category, min character length, exclusion keywords) with check mark (`✓`) validation and save feedback.

The authenticated app opens on the Calendar tab. The bottom navigation provides Calendar, optional To-Do List, optional Payroll, and Settings. The `Schedule Calendar` app title remains at the top of each main tab.

## Calendar

1. Month View shows the year control, month title and previous/next arrows, a Day switch, Search, and Add on one row. Selecting a date opens its Day timeline. Day View shows the selected date and day-navigation arrows; its Month switch returns to the month grid. The year control opens Year View; when Year View is active, only the app header remains above the calendar.
2. Year View is a continuous vertical list from 1920 through 2100. Each year has a large, left-aligned title and a 3 × 4 grid of Sunday–Saturday mini-months without weekday labels. The current month and today's date are highlighted in red.
3. Tapping a mini-month exits Year View and opens that month, fetching events when the selected year changes. Tapping the bottom Calendar tab exits Year/Day View and returns to today.
4. Day View scrolls through 24 hourly slots, shows a red current-time line, and positions timed event blocks with title, time, and event-type color. Tap an empty hour to open a New Event form prefilled with that date and hour; tap an event block to open Event Details.
5. Search opens event search. Add opens the New Event or Add Job Shift actions. Event creation and editing use Apple-style sheets, date pickers, and the hybrid time picker for 24-hour entry or `:00`, `:15`, `:30`, and `:45` presets.
6. Event details support event type, notes, independent start/end timezones, recurring schedules, and single/future-series edits or deletion. Repeat settings include Daily, Weekly, Biweekly, Monthly, Yearly, and Custom (Sun–Sat); custom repeat days are selected with weekday pills in Add/Edit and Event Details. Changing an event's start time preserves its prior duration.
7. Event notifications can be enabled per event and configured for `0`, `5`, `10`, `15`, `30`, `60`, or `1440` minutes before the event.
8. Saving a birthday in the profile creates yearly all-day Birthday events from the birth year through the current year plus nine. The `showBirthdayAge` setting controls localized age text in event titles.

## Calendar Job Associations

1. Tap the Calendar header's **+** button and choose **Add Job Shift**.
2. The Apple-style **Select Job** sheet lists saved jobs and provides **+ New Job** to create a profile inline.
3. Selecting a job opens an event with `eventType` set to `Job`, the selected `jobId`, the job title, and its workplace as notes. A linked-job row can change the selection later.
4. A job shift can include a break (`0`, `15`, `30`, `45`, `60`, `90`, or custom minutes), a deduction, an allowance type (`None`, `Meal`, `Bonus`, or `Other`) and amount, plus the normal event notification settings. When no saved job is linked, enter a custom Shift Salary for that event.
5. Saving refreshes Calendar data. Payroll uses the linked job and shift details to calculate worked hours and earnings.

## To-Do List

1. Enable or disable this optional tab during initial setup or in Settings.
2. The list opens on **Active** and offers **Active**, **All**, **Favorites**, and **Completed** segments. The sort action switches between due date and title (A–Z).
3. Apple-style modals and pickers create and edit task title, description, category, priority, due date/time, reminder, and favorite state.
4. Tasks can be completed or favorited from the list and linked to calendar events. Linked task events synchronize with the To-Do item.

## Payroll

1. Open **Payroll** and choose **Yearly** or **Monthly** with the segmented control. Use the period arrows to navigate; tapping the Payroll tab resets the selected date to today.
2. The circular summary shows the selected period target, earned-to-date amount, worked hours, and estimated pay. Tap the target badge to edit the target.
3. Use **Gross / withTax** to switch between gross amounts and take-home estimates after fixed and shift deductions plus the saved tax rate. **View Breakdown** itemizes base pay, transportation, shift allowances, bonus pay, deductions, and tax.
4. The per-job table lists worked hours, estimated pay, and earned-to-date amounts, followed by a total row. Hourly shifts use hours after unpaid breaks, daily jobs count distinct worked dates, and salary profiles use their configured base rate.
5. **Add New Job** and **Add Bonus Pay** remain available below the dashboard. Bonus records in the selected period appear in **Bonus Pay**.
6. Tap the Payroll gear to open **Job Settings**. Manage job salary and transportation rates, all bonus records, tax enablement/rate, fixed monthly deductions, and the payroll target in localized Apple-style cards.
7. The default tax rate and target follow currency (`10.21%` and `¥50,000` for JPY; `0%` and `$1,000` for USD). Custom settings are saved to the authenticated user profile.
8. Job events without a linked job remain in **Unlinked Work Shifts** and use their individual Shift Salary. A zero-salary shift remains visible but does not add its duration to worked hours.

## Settings & Account

1. Initial setup enables To-Do List, Payroll, notifications, and Birthday Age Display by default; each preference can later be changed in Settings.
2. Settings provides profile and account controls, language (`en`/`ja`), timezone, optional To-Do/Payroll/notification preferences, and the `showBirthdayAge` preference.
3. Choose System, Light, or Dark in Theme settings. The selected theme is saved locally and applied across the app.
4. Account actions include changing the password, requesting an email-delivered password reset code, logging out with confirmation, and permanently deleting the account.
5. Contact the app team through the bilingual **Contact & Feedback / お問い合わせ・ご要望** form. Choose UI / Design Improvement, Bug Report, Feature Request, or General Inquiry, then provide a subject and details.
6. Submission shows a standard confirmation. GitHub issue creation and content-based Copilot/owner triage happen silently on the authenticated backend; the form and API response do not expose issue identifiers or internal triage details.

## Inquiry Triage (Internal)

1. UI changes and bug fixes qualify for automatic triage when the text meets minimum lengths and is not personal account support.
2. Feature requests qualify only when their content relates to Calendar, To-Do List, or Payroll. General inquiries, personal account support, and overly short requests wait for owner approval.
3. Eligible issues receive `user-inquiry` and `copilot-auto-update`; the GitHub Actions workflow assigns them to Copilot. Other submissions receive `user-inquiry` and `needs-owner-approval` and remain open for owner review. The issue body retains the internal rule category and reason.
