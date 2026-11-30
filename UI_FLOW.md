# UI Flow

## Main Navigation

The authenticated app opens on the Calendar tab. The bottom navigation provides Calendar, optional To-Do List, optional Payroll, and Settings. Main tabs retain the Schedule Calendar app header.

## Settings Inquiries

1. Open **Settings** and choose **Contact & Feedback**.
2. Select **UI / Design Improvement**, **Bug Report**, **Feature Request**, or **General Inquiry**, then enter a subject and details.
3. Submit the form to receive a standard confirmation. The form and API response do not expose GitHub issue identifiers or Copilot triage details.
4. The authenticated backend creates the repository issue and silently evaluates its content. UI changes and bug fixes qualify when the subject has at least four characters, details have at least ten characters, and the request is not personal account support. Feature requests qualify only when they match Calendar, To-Do List, or Payroll; all other requests wait for owner approval.
5. Eligible issues receive `user-inquiry` and `copilot-auto-update`; the GitHub Actions workflow assigns them to Copilot. Other submissions receive `user-inquiry` and `needs-owner-approval` and remain open for owner review. The issue body retains the internal rule category and reason.

## Payroll

1. Open **Payroll** and choose **Yearly**, **Monthly**, or **Daily** with the segmented control. Use the period arrows to navigate; **Today / 今月に戻る** returns to the current date.
2. The circular summary shows the selected period target, earned-to-date amount, worked hours, and estimated pay. Tap the target badge to edit the target.
3. Use **Gross / withTax** to switch between gross amounts and take-home estimates after fixed and shift deductions plus the saved tax rate. **View Breakdown** itemizes base pay, transportation, shift allowances, bonus pay, deductions, and tax.
4. The per-job table lists worked hours, estimated pay, and earned-to-date amounts, followed by a total row. Hourly shifts use hours after unpaid breaks, daily jobs count distinct worked dates, and salary profiles use their configured base rate.
5. **Add New Job** and **Add Bonus Pay** remain available below the dashboard. Bonus records in the selected period appear in **Bonus Pay**.
6. Tap the Payroll gear to open **Job Settings**. Manage job salary and transportation rates, all bonus records, tax enablement/rate, fixed monthly deductions, and the payroll target in localized Apple-style cards.
7. The default tax rate and target follow currency (`10.21%` and `¥50,000` for JPY; `0%` and `$1,000` for USD). Custom settings are saved to the authenticated user profile.
8. Existing Job events without a job profile remain in **Unlinked Work Shifts** and use the locally saved default hourly rate.

## Calendar Job Associations

1. Tap the Calendar header’s **+** button to choose **New Event** or **Add Job Shift**.
2. **Add Job Shift** opens an Apple-style **Select Job** sheet listing each saved job’s title, place, and salary summary. Use **+ New Job** to create a profile without leaving Calendar.
3. Selecting a job opens the event sheet with `eventType` set to `Job`, `jobId` set to the selected profile, the title filled from the job title, and Notes filled from its place.
4. When creating or editing an event, choosing the `Job` calendar type opens the same job selector. The linked-job row can be used to change the selection. Event details also allow selecting or changing the linked job.
5. Job shifts can specify a break (`0`, `15`, `30`, `45`, `60`, `90`, or custom minutes), a currency-based deduction, an allowance type (`None`, `Meal`, `Bonus`, or `Other`), and an allowance amount. The details page saves these values with the event; its notification toggle and alert timing remain available.
6. Saving the event refreshes calendar data; Payroll deducts breaks from worked hours, adds linked-job transportation and shift allowances, subtracts shift deductions, then applies configured tax for take-home estimates. Job-profile API requests require the signed-in user's Bearer token and only expose that user's profiles.
