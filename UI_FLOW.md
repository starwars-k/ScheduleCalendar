# UI Flow

## Main Navigation

The authenticated app opens on the Calendar tab. The bottom navigation provides Calendar, optional To-Do List, optional Payroll, and Settings. Main tabs retain the Schedule Calendar app header.

## Payroll

1. Open **Payroll** and use the month arrows to choose the month being reviewed.
2. The income summary shows estimated monthly and annual totals in the account currency.
3. Use **Add New Job** to open the Apple-style job sheet. Enter a title, optional place, salary type (Yearly, Monthly, Daily, or Hourly), and salary amount.
4. Saved job cards show their rate, estimated monthly and annual earnings, and linked shift activity. Use the edit or delete controls to maintain a profile. Deleting a profile unlinks its calendar events.
5. Hourly jobs calculate from linked shift hours; daily jobs count distinct linked work dates; monthly jobs use the monthly base rate; yearly jobs use the annual base rate divided across months.
6. Existing Job events without a job profile remain in **Unlinked Work Shifts** and use the locally saved default hourly rate.

## Calendar Job Associations

Calendar events may carry an optional `jobId`. The Payroll page uses that association to attribute shift time to the matching job profile. Job-profile API requests require the signed-in user's Bearer token and only expose that user's profiles.
