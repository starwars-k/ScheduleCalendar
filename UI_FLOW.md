# UI Flow

## Main Navigation

The authenticated app opens on the Calendar tab. The bottom navigation provides Calendar, optional To-Do List, optional Payroll, and Settings. Main tabs retain the Schedule Calendar app header.

## Settings Inquiries

1. Open **Settings** and choose **Contact & Feature Request**.
2. Select **Calendar / App Feature**, **Bug Report**, **UI / Design Improvement**, **New Feature**, or **General Inquiry**; enter a subject and details.
3. The guide explains three content rules: UI changes and bug fixes qualify; new features must relate to Calendar, To-Do List, or Payroll; everything else waits for owner approval.
4. Copilot eligibility also requires the switch to be on, a subject of at least four characters, details of at least ten characters, and a request that is not personal account support. A live status pill updates with the current decision and reason as the category and text change.
5. Submitting requires an authenticated session and creates a GitHub issue. The form clearly warns that its content is public and should not include passwords or sensitive personal information.
6. Eligible issues receive `user-inquiry` and `copilot-auto-update`; the GitHub Actions workflow assigns them to Copilot. Other submissions receive `user-inquiry` and `needs-owner-approval` and remain open for owner review.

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
