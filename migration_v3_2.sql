-- OT Tracker 3.2: run ONCE (safe to rerun) on your existing 3.1 database.
-- No table drops, data rewrites, user creation, role changes or salary modifications.
-- Back up production first. Manager-only account directory and idempotent linking.
begin;
create or replace function public.ot_account_directory()
returns table(employee_id uuid, employee_code text, full_name text, employee_email text, active boolean, login_email text, login_status text)
language plpgsql stable security definer set search_path='' as $$
begin
  if not ot_private.is_manager() then raise exception 'Manager access required' using errcode='42501'; end if;
  return query
  select e.id,e.employee_code,e.full_name,e.email,e.active,linked.email::text,
    case when a.role='manager' then 'manager (protected)'
         when a.user_id is not null and not e.active then 'inactive'
         when a.user_id is not null and lower(linked.email) is distinct from lower(e.email) then 'email mismatch'
         when a.user_id is not null and linked.email_confirmed_at is null then 'linked / unconfirmed'
         when a.user_id is not null then 'linked'
         when candidate.id is null then 'create Auth user first'
         when candidate.email_confirmed_at is null then 'confirm Auth email first'
         when other.user_id is not null then 'Auth user already assigned'
         when not e.active then 'inactive'
         else 'ready to link' end::text
  from public.ot_employees e
  left join public.ot_accounts a on a.employee_id=e.id
  left join auth.users linked on linked.id=a.user_id
  left join lateral (select u.id,u.email_confirmed_at from auth.users u where lower(u.email)=lower(e.email) order by u.id limit 1) candidate on true
  left join public.ot_accounts other on other.user_id=candidate.id
  order by e.full_name,e.employee_code;
end $$;
create or replace function public.ot_link_employee_login(p_employee_id uuid)
returns text language plpgsql security definer set search_path='' as $$
declare e public.ot_employees%rowtype; uid uuid; confirmed_at timestamptz; a public.ot_accounts%rowtype;
begin
  if not ot_private.is_manager() then raise exception 'Manager access required' using errcode='42501'; end if;
  select * into e from public.ot_employees where id=p_employee_id for update;
  if not found or not e.active then raise exception 'Active employee required'; end if;
  select u.id,u.email_confirmed_at into uid,confirmed_at from auth.users u where lower(u.email)=lower(e.email) order by u.id limit 1;
  if uid is null then raise exception 'Create the matching user in Supabase Authentication first'; end if;
  if confirmed_at is null then raise exception 'Confirm the Auth email first'; end if;
  select * into a from public.ot_accounts where user_id=uid;
  if found then
    if a.role='employee' and a.employee_id=e.id then return 'Already linked'; end if;
    raise exception 'Auth user already has an account; existing role or link will not be changed';
  end if;
  if exists(select 1 from public.ot_accounts x where x.employee_id=e.id) then raise exception 'Employee already has a different login; contact SQL administrator'; end if;
  insert into public.ot_accounts(user_id,employee_id,role) values(uid,e.id,'employee') on conflict(user_id) do nothing;
  if not found then
    if exists(select 1 from public.ot_accounts x where x.user_id=uid and x.employee_id=e.id and x.role='employee') then return 'Already linked'; end if;
    raise exception 'Login was assigned concurrently; refresh account directory';
  end if;
  return 'Employee login linked';
end $$;
-- Managers may unlink employee accounts only. Auth identity, attendance and pay data remain.
create or replace function public.ot_unlink_employee_login(p_employee_id uuid)
returns text language plpgsql security definer set search_path='' as $$
declare e public.ot_employees%rowtype;
begin
  if not ot_private.is_manager() then raise exception 'Manager access required' using errcode='42501'; end if;
  select * into e from public.ot_employees where id=p_employee_id for update;
  if not found then raise exception 'Employee not found'; end if;
  if exists(select 1 from public.ot_accounts a where a.employee_id=e.id and a.role='manager') then raise exception 'Manager account protected'; end if;
  delete from public.ot_accounts a where a.employee_id=e.id and a.role='employee' and a.user_id<>auth.uid();
  if not found then return 'No employee login linked'; end if;
  return 'Login unlinked; employee records retained';
end $$;
revoke all on function public.ot_account_directory(),public.ot_link_employee_login(uuid),public.ot_unlink_employee_login(uuid) from public,anon,authenticated;
grant execute on function public.ot_account_directory(),public.ot_link_employee_login(uuid),public.ot_unlink_employee_login(uuid) to authenticated;
commit;
