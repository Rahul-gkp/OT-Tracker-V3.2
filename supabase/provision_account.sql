-- ONLY FOR NEW PROJECTS without any manager. Create the Auth user first.
-- Run as SQL administrator, replace the placeholder, and verify the result.
-- Existing 3.1 installations already have manager/employee mappings: do not bootstrap again.
insert into public.ot_accounts(user_id,role)
select id,'manager' from auth.users where lower(email)=lower('manager@example.com')
on conflict(user_id) do nothing;
-- Read-only verification. A manager link is intentionally never overwritten.
select a.user_id,u.email,a.role,a.employee_id,e.employee_code,e.active
from public.ot_accounts a join auth.users u on u.id=a.user_id
left join public.ot_employees e on e.id=a.employee_id;
-- In 3.2, use manager Login accounts to link confirmed employee Auth users.
