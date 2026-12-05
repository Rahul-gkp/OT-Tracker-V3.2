# OT Tracker V3.2 — Live Salary & Attendance Edition
Momentum Coaching · Vite + Supabase · Desktop and mobile · Charcoal / lime / lavender

This is an upgrade of the original V3.1 Cloud source, retaining its attendance, employee directory, overtime, deductions, reports, Excel import/export, existing Momentum logo and database. No sample employee data or real credentials are bundled. V3.2 does not wipe or recreate your existing project.

## Upgrade your working V3.1 project (recommended)
1. Back up your current Supabase database and old V3.1 source folder. Extract this ZIP to a **new folder**. Open it in VS Code.
2. Copy the two values from your old working `.env` into the blank `.env` supplied here (never copy a service-role key or database password). Use your existing project, not a new one.
   ```env
   VITE_SUPABASE_URL=https://YOUR_PROJECT_ID.supabase.co
   VITE_SUPABASE_PUBLISHABLE_KEY=sb_publishable_YOUR_KEY
   ```
3. In Supabase → SQL Editor → New query, paste and run **only `migration_v3_2.sql`** at the root of this folder. It is identical to `supabase/migration_v3_2.sql`; run one copy only. It creates/replaces three manager-only RPCs and grants authenticated execution. It does not modify any existing employee, salary, attendance, overtime, deduction, Auth or role rows. It is safe to rerun. No manual employee INSERT query is needed for existing accounts.
4. In the VS Code terminal (Node 20+), run:
   ```powershell
   npm install
   npm test
   npm run dev
   ```
   Open the printed localhost URL (normally http://localhost:5173). Sign in with your original manager and employee passwords. Use normal Chrome for the manager, Incognito for the employee to avoid shared local session storage.
5. To deploy after testing: `npm run build` → publish `dist/` to your static host. Set the two VITE_ variables at build time. Configure Supabase Auth Site URL and redirect allowlist for your dev and production URL. Use HTTPS in production. The browser receives only the publishable key; RLS enforces access.

**For a completely new project only:** run `supabase/base_schema_v3_1.sql` first, then `migration_v3_2.sql`. Disable public signups in Supabase Auth; create the first manager via Authentication → Users; edit the placeholder in `supabase/provision_account.sql` and run the manager bootstrap. Do not use the bootstrap on your already-configured project. See SECURITY-CHECKLIST.md and TESTING.md.

## What's new
- Employee Dashboard shows assigned monthly salary, daily rate, estimated net earned, approved net estimate, pending additional earnings, and credited days/progress.
- My earnings shows the selected month's day-by-day approved/pending base and OT, deductions, and net estimates. Today's attendance page shows a projected daily base. Local writes refresh immediately; Dashboard and Earnings poll every 15 seconds while visible and not editing a month input. Refresh button updates manually. Not a push-based realtime subscription.
- Manager: Salary dashboard uses the employee filter; a manager linked to their own profile can view personal earnings when no filter is selected. An unlinked manager selects an employee. Monthly reports include approved/pending and estimated net earnings.
- Salary statement: My earnings → Print / Save salary slip PDF → select **Save as PDF** in your browser print dialog. Branded, A4 portrait, with a clear estimate label. It is not an official payroll slip.
- Login accounts: managers can list, link and unlink employee logins without entering SQL or seeing passwords. Existing manager roles are protected. Everyone can change their own password or request a password reset email, subject to Supabase Auth configuration.

## Salary calculation policy (review before real payroll)
The app uses current `ot_pay_rates.monthly_salary`, `multiplier`, `ot_employees.working_days` and `paid_hours`. Base daily rate = salary / working days. A present record with an open check-in is a **projected pending full day**, not time-proportional pay. Completed pending attendance remains pending until reviewed. Approved present with checkout earns an approved full day. Base is capped at assigned salary; approved days take priority, then pending days by date. Paise are allocated cumulatively to avoid a rounding shortfall at the cap. Day-to-day values can differ by one paise as approvals shift allocation. Leave, absent, rejected and missing dates have zero base accrual under this illustrative policy; paid leave and paid holidays are not configured. No automatic late deduction. Overtime = unique approved minutes × salary / working days / paid hours × multiplier / 60. Overlapping OT intervals are merged per day; pending minutes exclude approved overlaps; OT nominal entry estimates can differ from merged totals. Recorded deductions are subtracted once from approved net. Future dates are excluded from earnings as of today (IST). Approved net = approved base + approved OT − recorded deductions. Estimated net = approved net + pending base + pending OT. Negative values remain visible. The Daily attendance card is a standalone day's projection, before monthly cap, OT or deductions. Rates are current, not frozen: editing salary/settings recalculates past months. This is an accrual estimate, not a disbursement record, final salary, statutory deduction calculation or official payslip. Validate company rules, including paid leave and salary rounding, before production use. Salary history snapshots and finalized payroll are future features.

## Manager and employee workflows
### Assign a salary
Manager → Employees → Edit employee → Monthly salary (₹), Paid hours/day, Working days/month, OT multiplier → Save. Employee → My earnings → select current month → Refresh. A missing salary row is reported as not assigned; an assigned zero is displayed as ₹0. Use the same employee code and linked login.
### Link a new employee login
1. Manager adds employee master with unique email/code in Employees.
2. A trusted Supabase Auth administrator creates or invites that exact email under Authentication → Users and confirms the email (as appropriate). Set an initial password securely or use the invite flow. Do not share a manager account.
3. Manager opens Login accounts → Refresh account directory → Link login. The server checks active employee, matching confirmed email, existing role/mapping and manager permissions. Repeating the same link is idempotent, and a different existing mapping is rejected. No service-role key is needed in the browser.
4. Employee logs in with own email/password. Managers can unlink employee logins or deactivate staff in Employees. Unlink removes only the OT Tracker account mapping, not the Auth identity or pay/attendance history. To revoke the Auth account itself or its sessions, use the Supabase Auth admin console. Manager role assignment remains SQL-admin only. Manager cannot see or reset another user's password from the app. Email changes must be coordinated by the Auth administrator; the directory reports mismatches. The server's RLS blocks unlinked/inactive accounts from records; open pages can display cached content until refreshed.
5. Password reset: user opens Login accounts → Send recovery email (or Forgot password on login). Supabase email and redirect configuration must be working. User can also change their password in Login accounts; if Supabase requires recent authentication, follow recovery email or sign in again. Configure secure password change, strong password policy, disable public signup, and enable MFA for administrative access as appropriate.

### Attendance / OT / imports
Daily attendance: Check in now / Check out now uses server time in IST. Manual attendance is for today only and remains pending. Manager approves completed attendance, can record attendance manually, and can review OT. Employees submit OT requests; managers approve/reject. Same-day OT only. No geolocation or biometric verification. Deductions are recorded explicitly by managers. Imports use the first sheet of .xls/.xlsx/.csv (templates in `templates/`); preview new records before saving. No silent overwrite. Manager uses Reports to export Excel or print reports/OT claims.

## Files
- `src/main.js`: UI, auth, Supabase queries and interactions
- `src/earnings.js`: pure salary accrual calculation
- `src/calculator.js`: legacy time/date calculations
- `src/styles.css`: responsive original premium UI plus salary cards
- `src/supabase.js`: Supabase browser client (publishable key only)
- `migration_v3_2.sql`: existing database upgrade
- `supabase/base_schema_v3_1.sql`: new projects only
- `tests/`: calculation regression tests
- `TESTING.md`: live acceptance and security checks

Dependency installation needs internet access to npm and the official SheetJS CDN. The ZIP does not include node_modules or a compiled dist. Run `npm test` and `npm run build` after installing. No SQL migration was applied remotely by the creator; run it in your Supabase project yourself.
