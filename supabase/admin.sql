-- =====================================================================
--  Food Truck Portfolio: admin access
--  Lets the people listed in foodtruck_admins edit everything from
--  admin.html, see and manage orders, and upload screenshots/videos.
--  Visitors (and any other users in this shared database) stay read-only.
--
--  BEFORE running: create your login in Supabase → Authentication → Users
--  → Add user → Create new user (email + password, tick "Auto Confirm User").
--  Then run this in SQL Editor. Safe to re-run.
--  If you ever re-run schema.sql, run this file again afterwards.
-- =====================================================================

-- ---------- Who is an admin ----------
create table if not exists public.foodtruck_admins (
  user_id uuid primary key references auth.users(id) on delete cascade,
  email   text
);
alter table public.foodtruck_admins enable row level security;

drop policy if exists "Admins can see their own admin row" on public.foodtruck_admins;
create policy "Admins can see their own admin row" on public.foodtruck_admins
  for select to authenticated using (user_id = auth.uid());
grant select on public.foodtruck_admins to authenticated;

-- Make bsean@buildmomentum.xyz an admin (the login must already exist).
-- To add someone else later, run this line again with their email.
insert into public.foodtruck_admins (user_id, email)
select id, email from auth.users where email = 'bsean@buildmomentum.xyz'
on conflict (user_id) do nothing;

-- true when the logged-in user is in foodtruck_admins
create or replace function public.foodtruck_is_admin()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (select 1 from public.foodtruck_admins where user_id = (select auth.uid()));
$$;
grant execute on function public.foodtruck_is_admin() to authenticated;


-- ---------- Admins can edit the portfolio ----------
do $$
declare t text;
begin
  foreach t in array array['foodtruck_profile', 'foodtruck_dishes', 'foodtruck_recipe_steps', 'foodtruck_works', 'foodtruck_work_media']
  loop
    execute format('drop policy if exists "Admins can edit" on public.%I', t);
    execute format('create policy "Admins can edit" on public.%I for all to authenticated
                      using (public.foodtruck_is_admin()) with check (public.foodtruck_is_admin())', t);
    execute format('grant select, insert, update, delete on public.%I to authenticated', t);
  end loop;
end $$;


-- ---------- Chef's Special: choose which projects get the red stamp on their recipe card ----------
alter table public.foodtruck_works
  add column if not exists is_chefs_special boolean not null default false;


-- ---------- Orders: a status column, and admins can read/update/delete ----------
alter table public.foodtruck_orders
  add column if not exists status text not null default 'new';
alter table public.foodtruck_orders drop constraint if exists foodtruck_orders_status_check;
alter table public.foodtruck_orders
  add constraint foodtruck_orders_status_check check (status in ('new', 'preparing', 'done', 'cancelled'));

drop policy if exists "Admins can read orders"   on public.foodtruck_orders;
drop policy if exists "Admins can update orders" on public.foodtruck_orders;
drop policy if exists "Admins can delete orders" on public.foodtruck_orders;
create policy "Admins can read orders"   on public.foodtruck_orders for select to authenticated using (public.foodtruck_is_admin());
create policy "Admins can update orders" on public.foodtruck_orders for update to authenticated using (public.foodtruck_is_admin()) with check (public.foodtruck_is_admin());
create policy "Admins can delete orders" on public.foodtruck_orders for delete to authenticated using (public.foodtruck_is_admin());
grant select, update, delete on public.foodtruck_orders to authenticated;


-- ---------- Storage: admins can upload/replace/delete files in the "foodtruck" bucket ----------
drop policy if exists "Foodtruck admins can list files"   on storage.objects;
drop policy if exists "Foodtruck admins can upload files" on storage.objects;
drop policy if exists "Foodtruck admins can update files" on storage.objects;
drop policy if exists "Foodtruck admins can delete files" on storage.objects;
create policy "Foodtruck admins can list files"   on storage.objects for select to authenticated using (bucket_id = 'foodtruck' and public.foodtruck_is_admin());
create policy "Foodtruck admins can upload files" on storage.objects for insert to authenticated with check (bucket_id = 'foodtruck' and public.foodtruck_is_admin());
create policy "Foodtruck admins can update files" on storage.objects for update to authenticated using (bucket_id = 'foodtruck' and public.foodtruck_is_admin());
create policy "Foodtruck admins can delete files" on storage.objects for delete to authenticated using (bucket_id = 'foodtruck' and public.foodtruck_is_admin());


-- Check: should list your email. If it's empty, create the login first (see top), then run this file again.
select email as "admins" from public.foodtruck_admins;
