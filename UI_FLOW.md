# UI Flow

## Main Navigation

The authenticated app opens on the Calendar tab. The bottom navigation provides Calendar, optional To-Do List, optional Payroll, and Settings. Main tabs retain the Schedule Calendar app header.

## Payroll

1. Open **Payroll** and choose **Yearly**, **Monthly**, or **Daily** with the segmented control. Use the period arrows to navigate; **Today / 今月に戻る** returns to the current date.
2. The circular summary shows the selected period target, earned-to-date amount, worked hours, and estimated pay. Tap the target badge to edit the target.
3. Use **Gross / withTax** to switch between gross amounts and take-home estimates after the saved fixed deduction and tax rate. **View Breakdown** shows base pay, transportation, allowances, bonus, deductions, and tax.
4. The per-job table lists worked hours, estimated pay, and earned-to-date amounts, followed by a total row. Hourly shifts use saved hours, daily jobs count distinct worked dates, and salary profiles use their configured base rate.
5. **Add New Job** and **Add Bonus Pay** remain available below the dashboard. Bonus records in the selected period appear in **Bonus Pay**.
6. Tap the Payroll gear to open **Job Settings**. Manage job salary and transportation rates, all bonus records, tax enablement/rate, fixed monthly deductions, and the payroll target in localized Apple-style cards.
7. The default tax rate and target follow currency (`10.21%` and `¥50,000` for JPY; `0%` and `$1,000` for USD). Custom settings are saved to the authenticated user profile.
8. Existing Job events without a job profile remain in **Unlinked Work Shifts** and use the locally saved default hourly rate.

## Calendar Job Associations

1. Tap the Calendar header’s **+** button to choose **New Event** or **Add Job Shift**.
2. **Add Job Shift** opens an Apple-style **Select Job** sheet listing each saved job’s title, place, and salary summary. Use **+ New Job** to create a profile without leaving Calendar.
3. Selecting a job opens the event sheet with `eventType` set to `Job`, `jobId` set to the selected profile, the title filled from the job title, and Notes filled from its place.
4. When creating or editing an event, choosing the `Job` calendar type opens the same job selector. The linked-job row can be used to change the selection. Event details also allow selecting or changing the linked job.
5. Saving the event refreshes calendar data; Payroll attributes its hours or workdays to the linked job. Job-profile API requests require the signed-in user's Bearer token and only expose that user's profiles.
