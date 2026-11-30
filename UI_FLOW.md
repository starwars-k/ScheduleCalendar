# UI Flow

## Main Navigation

The authenticated app opens on the Calendar tab. The bottom navigation provides Calendar, optional To-Do List, optional Payroll, and Settings. Main tabs retain the Schedule Calendar app header.

## Payroll

1. Open **Payroll** and use the month arrows to choose the month being reviewed.
2. The income summary shows estimated monthly and annual totals in the account currency.
3. Use **Add New Job** to open the Apple-style job sheet. Enter a title, optional place, salary type (Yearly, Monthly, Daily, or Hourly), and salary amount.
4. Saved job cards show their rate, estimated monthly and annual earnings, and linked shift activity. Use the edit or delete controls to maintain a profile. Deleting a profile unlinks its calendar events and bonuses.
5. Hourly jobs calculate from linked shift hours; daily jobs count distinct linked work dates; monthly jobs use the monthly base rate; yearly jobs use the annual base rate divided across months.
6. Existing Job events without a job profile remain in **Unlinked Work Shifts** and use the locally saved default hourly rate.
7. Use **Add Bonus Pay** to record a bonus title, amount, date, optional job, and notes. The date uses an Apple-style calendar picker; job linking uses an Apple-style selector.
8. Bonus records for the selected month appear in **Bonus Pay**. Edit or delete a record from its card. The income summary shows monthly and annual calculations as Base/Shift Pay + Bonus Pay = Total Pay.
9. Tap the Payroll gear to open **Job Settings**. Manage job salary and transportation rates, all bonus records, tax enablement/rate, fixed monthly deductions, and the payroll target in localized Apple-style cards.
10. The default tax rate and target follow currency (`10.21%` and `¥50,000` for JPY; `0%` and `$1,000` for USD). Custom settings are saved to the authenticated user profile.

## Calendar Job Associations

1. Tap the Calendar header’s **+** button to choose **New Event** or **Add Job Shift**.
2. **Add Job Shift** opens an Apple-style **Select Job** sheet listing each saved job’s title, place, and salary summary. Use **+ New Job** to create a profile without leaving Calendar.
3. Selecting a job opens the event sheet with `eventType` set to `Job`, `jobId` set to the selected profile, the title filled from the job title, and Notes filled from its place.
4. When creating or editing an event, choosing the `Job` calendar type opens the same job selector. The linked-job row can be used to change the selection. Event details also allow selecting or changing the linked job.
5. Saving the event refreshes calendar data; Payroll attributes its hours or workdays to the linked job. Job-profile API requests require the signed-in user's Bearer token and only expose that user's profiles.
