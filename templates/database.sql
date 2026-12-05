-- OT Tracker 3.1. Run as project owner in SQL Editor. New ot_ tables, no destructive changes.
begin;
create schema if not exists ot_private;
revoke all on schema ot_private from public, anon, authenticated;
grant usage on schema ot_private to authenticated;
create table if not exists public.ot_employees (
 id uuid primary key default gen_random_uuid(), employee_code text not null unique check(length(trim(employee_code)) between 1 and 80), full_name text not null check(length(trim(full_name)) between 1 and 150), email text not null check(position('@' in email)>1), phone text not null default '', department text not null default '', designation text not null default '', branch text not null default '', joining_date date, shift_start time not null default '09:30', shift_end time not null default '18:30', paid_hours numeric(4,2) not null default 8 check(paid_hours>0 and paid_hours<=24), working_days integer not null default 26 check(working_days between 1 and 31), active boolean not null default true, created_at timestamptz not null default now(), check(shift_end>shift_start));
create unique index if not exists ot_employees_email on public.ot_employees(lower(email));
-- Only SQL administrator provisions and changes roles; never writable by browser roles.
create table if not exists public.ot_accounts (user_id uuid primary key references auth.users(id) on delete cascade, employee_id uuid unique references public.ot_employees(id), role text not null check(role in ('employee','manager')), check(role='manager' or employee_id is not null));
create table if not exists public.ot_pay_rates (employee_id uuid primary key references public.ot_employees(id), monthly_salary numeric(12,2) not null default 0 check(monthly_salary>=0), multiplier numeric(5,2) not null default 1 check(multiplier>=0));
create table if not exists public.ot_attendance (
 id uuid primary key default gen_random_uuid(), employee_id uuid not null references public.ot_employees(id), work_date date not null, check_in time, check_out time, status text not null default 'present' check(status in ('present','absent','leave')), source text not null default 'manager' check(source in ('manager','import','self_report','punch')), review text not null default 'pending' check(review in ('pending','approved','rejected')), shift_start time not null, shift_end time not null, note text not null default '' check(length(note)<=500), created_at timestamptz not null default now(), unique(employee_id,work_date), check((status='present' and check_in is not null and (check_out is null or check_out>=check_in)) or (status<>'present' and check_in is null and check_out is null)), check(shift_end>shift_start), check(review<>'approved' or status<>'present' or check_out is not null));
create table if not exists public.ot_overtime (id uuid primary key default gen_random_uuid(), employee_id uuid not null references public.ot_employees(id), work_date date not null, start_time time not null, end_time time not null, purpose text not null check(length(trim(purpose)) between 1 and 500), review text not null default 'pending' check(review in ('pending','approved','rejected')), created_at timestamptz not null default now(), unique(employee_id,work_date,start_time,end_time), check(end_time>start_time));
create table if not exists public.ot_deductions (id uuid primary key default gen_random_uuid(), employee_id uuid not null references public.ot_employees(id), work_date date not null, amount numeric(12,2) not null check(amount>0), reason text not null check(length(trim(reason)) between 1 and 500), created_at timestamptz not null default now());
create index if not exists ot_attendance_month on public.ot_attendance(work_date,employee_id);
create index if not exists ot_overtime_month on public.ot_overtime(work_date,employee_id);
create index if not exists ot_deductions_month on public.ot_deductions(work_date,employee_id);
create or replace function ot_private.is_manager() returns boolean language sql stable security definer set search_path='' as $$ select exists(select 1 from public.ot_accounts a left join public.ot_employees e on e.id=a.employee_id where a.user_id=auth.uid() and a.role='manager' and (a.employee_id is null or e.active)) $$;
create or replace function ot_private.employee_id() returns uuid language sql stable security definer set search_path='' as $$ select a.employee_id from public.ot_accounts a join public.ot_employees e on e.id=a.employee_id where a.user_id=auth.uid() and e.active $$;
revoke all on function ot_private.is_manager(), ot_private.employee_id() from public,anon,authenticated;
grant execute on function ot_private.is_manager(), ot_private.employee_id() to authenticated;
-- Active users read their own records; managers manage records. No client account writes.
do $$ declare t text; begin foreach t in array array['ot_employees','ot_accounts','ot_pay_rates','ot_attendance','ot_overtime','ot_deductions'] loop execute format('alter table public.%I enable row level security',t); execute format('revoke all on public.%I from public, anon, authenticated',t); execute format('grant select on public.%I to authenticated',t); end loop; end $$;
drop policy if exists own_account on public.ot_accounts;
create policy own_account on public.ot_accounts for select to authenticated using(user_id=auth.uid());
drop policy if exists employee_read on public.ot_employees;
create policy employee_read on public.ot_employees for select to authenticated using(ot_private.is_manager() or id=ot_private.employee_id());
drop policy if exists employee_manage on public.ot_employees;
create policy employee_manage on public.ot_employees for all to authenticated using(ot_private.is_manager()) with check(ot_private.is_manager());
grant insert,update on public.ot_employees to authenticated;
do $$ declare t text; begin foreach t in array array['ot_pay_rates','ot_attendance','ot_overtime','ot_deductions'] loop execute format('drop policy if exists own_read on public.%I',t); execute format('create policy own_read on public.%I for select to authenticated using (ot_private.is_manager() or employee_id=ot_private.employee_id())',t); execute format('drop policy if exists manager_write on public.%I',t); execute format('create policy manager_write on public.%I for all to authenticated using (ot_private.is_manager()) with check (ot_private.is_manager())',t); execute format('grant insert,update on public.%I to authenticated',t); end loop; end $$;
grant delete on public.ot_deductions to authenticated;
-- Only own pending overtime can be submitted, cannot approve or edit records via API.
drop policy if exists employee_ot_insert on public.ot_overtime;
create policy employee_ot_insert on public.ot_overtime for insert to authenticated with check(employee_id=ot_private.employee_id() and review='pending' and work_date <= (now() at time zone 'Asia/Kolkata')::date);
-- Daily self-report and real server-clock punches. Employee cannot write attendance directly.
create or replace function public.ot_record_today(p_action text,p_in time default null,p_out time default null,p_status text default 'present',p_note text default '') returns void language plpgsql security definer set search_path='' as $$
declare eid uuid:=ot_private.employee_id(); d date:=(now() at time zone 'Asia/Kolkata')::date; t time:=date_trunc('second',now() at time zone 'Asia/Kolkata')::time; e public.ot_employees%rowtype; a public.ot_attendance%rowtype;
begin
 if eid is null then raise exception 'No active employee account'; end if;
 select * into e from public.ot_employees where id=eid for update;
 if not found or not e.active then raise exception 'No active employee account'; end if;
 select * into a from public.ot_attendance where employee_id=eid and work_date=d for update;
 if found and a.review<>'pending' then raise exception 'Reviewed attendance is locked. Contact your manager.'; end if;
 if p_action='in' then
  if a.id is not null then raise exception 'Attendance already exists for today'; end if;
  insert into public.ot_attendance(employee_id,work_date,check_in,status,source,shift_start,shift_end) values(eid,d,t,'present','punch',e.shift_start,e.shift_end);
 elsif p_action='out' then
  if a.id is null or a.source<>'punch' or a.check_out is not null or t<a.check_in then raise exception 'No open check-in for today'; end if;
  update public.ot_attendance set check_out=t where id=a.id;
 elsif p_action='manual' then
  if a.id is not null and a.source<>'self_report' then raise exception 'Existing punch or manager record cannot be replaced'; end if;
  if p_status not in ('present','absent','leave') or (p_status='present' and (p_in is null or p_in>t or (p_out is not null and (p_out<p_in or p_out>t)))) then raise exception 'Invalid attendance time or status'; end if;
  insert into public.ot_attendance(employee_id,work_date,check_in,check_out,status,source,review,shift_start,shift_end,note) values(eid,d,case when p_status='present' then p_in end,case when p_status='present' then p_out end,p_status,'self_report','pending',e.shift_start,e.shift_end,coalesce(p_note,'')) on conflict(employee_id,work_date) do update set check_in=excluded.check_in,check_out=excluded.check_out,status=excluded.status,note=excluded.note where ot_attendance.review='pending' and ot_attendance.source='self_report';
  if not found then raise exception 'Attendance was changed by a manager; refresh and retry'; end if;
 else raise exception 'Invalid action'; end if;
end $$;
revoke all on function public.ot_record_today(text,time,time,text,text) from public,anon,authenticated;
grant execute on function public.ot_record_today(text,time,time,text,text) to authenticated;
-- Manager-only atomic save of employee master and payroll; import is all-or-nothing.
create or replace function public.ot_save_employees(p_rows jsonb,p_edit_id uuid default null) returns void language plpgsql security invoker set search_path='' as $$
declare v jsonb; eid uuid;
begin
 if not ot_private.is_manager() then raise exception 'Manager access required'; end if;
 if jsonb_typeof(p_rows)<>'array' or jsonb_array_length(p_rows) not between 1 and 1000 or (p_edit_id is not null and jsonb_array_length(p_rows)<>1) then raise exception 'Invalid employee batch'; end if;
 for v in select value from jsonb_array_elements(p_rows) loop
  if p_edit_id is null then
   insert into public.ot_employees(employee_code,full_name,email,phone,department,designation,branch,joining_date,shift_start,shift_end,paid_hours,working_days)
   values(v->>'employee_code',v->>'full_name',v->>'email',coalesce(v->>'phone',''),coalesce(v->>'department',''),coalesce(v->>'designation',''),coalesce(v->>'branch',''),(v->>'joining_date')::date,(v->>'shift_start')::time,(v->>'shift_end')::time,(v->>'paid_hours')::numeric,(v->>'working_days')::integer) returning id into eid;
  else
   update public.ot_employees set employee_code=v->>'employee_code',full_name=v->>'full_name',email=v->>'email',phone=coalesce(v->>'phone',''),department=coalesce(v->>'department',''),designation=coalesce(v->>'designation',''),branch=coalesce(v->>'branch',''),joining_date=(v->>'joining_date')::date,shift_start=(v->>'shift_start')::time,shift_end=(v->>'shift_end')::time,paid_hours=(v->>'paid_hours')::numeric,working_days=(v->>'working_days')::integer where id=p_edit_id returning id into eid;
   if not found then raise exception 'Employee not found'; end if;
  end if;
  insert into public.ot_pay_rates(employee_id,monthly_salary,multiplier) values(eid,(v->>'monthly_salary')::numeric,(v->>'multiplier')::numeric) on conflict(employee_id) do update set monthly_salary=excluded.monthly_salary,multiplier=excluded.multiplier;
 end loop;
end $$;
revoke all on function public.ot_save_employees(jsonb,uuid) from public,anon,authenticated;
grant execute on function public.ot_save_employees(jsonb,uuid) to authenticated;
commit;


-- Assign first manager after schema creation.
insert into public.ot_accounts (user_id, role)
select id, 'manager' from auth.users
where lower(email) = lower('nishadr325@gmail.com')
on conflict (user_id) do nothing;

-- Verify manager assignment.
select u.email, a.role from public.ot_accounts a
join auth.users u on u.id = a.user_id
where lower(u.email) = lower('nishadr325@gmail.com');
select * from public.ot_employees;
update public.ot_accounts a
set employee_id = e.id
from auth.users u, public.ot_employees e
where a.user_id = u.id
and lower(u.email) = lower('rahul.nishad1372@gmail.com')
and lower(e.email) = lower(u.email)
and e.employee_code = 'TEST001'
and e.active = true
and a.role = 'employee'
returning a.user_id, a.employee_id, a.role;
select
    u.email,
    a.role,
    e.employee_code,
    e.full_name,
    p.monthly_salary,
    e.working_days,
    e.paid_hours,
    e.active
from public.ot_accounts a
join auth.users u on u.id = a.user_id
left join public.ot_employees e
    on e.id = a.employee_id
left join public.ot_pay_rates p
    on p.employee_id = e.id;