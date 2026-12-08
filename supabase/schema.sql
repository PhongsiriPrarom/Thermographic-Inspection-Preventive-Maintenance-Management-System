-- BLUECHIPS MICROHOUSE maintenance system
-- Run this whole script in Supabase SQL Editor (project owner).
create extension if not exists pgcrypto;

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  email text,
  full_name text,
  avatar_url text,
  role text not null default 'technician' check (role in ('admin','manager','supervisor','technician')),
  is_active boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.profiles add column if not exists is_active boolean not null default false;

create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  insert into public.profiles(id,email,full_name,avatar_url)
  values(new.id,new.email,coalesce(new.raw_user_meta_data->>'full_name',new.raw_user_meta_data->>'name'),new.raw_user_meta_data->>'avatar_url')
  on conflict (id) do update set email=excluded.email, full_name=coalesce(public.profiles.full_name,excluded.full_name), avatar_url=coalesce(public.profiles.avatar_url,excluded.avatar_url);
  return new;
end; $$;
drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created after insert on auth.users for each row execute procedure public.handle_new_user();

create or replace function public.is_workspace_member()
returns boolean language sql stable security definer set search_path=public as $$
  select exists(select 1 from public.profiles where id=auth.uid() and is_active=true);
$$;
create or replace function public.is_manager_or_admin()
returns boolean language sql stable security definer set search_path=public as $$
  select exists(select 1 from public.profiles where id=auth.uid() and is_active=true and role in ('admin','manager'));
$$;
create or replace function public.is_admin()
returns boolean language sql stable security definer set search_path=public as $$
  select exists(select 1 from public.profiles where id=auth.uid() and is_active=true and role='admin');
$$;

create table if not exists public.assets (
  id uuid primary key default gen_random_uuid(),
  asset_code text not null unique,
  name text not null,
  asset_type text not null default 'MDB',
  location text,
  room text,
  manufacturer text,
  model text,
  serial_no text,
  voltage text,
  capacity text,
  status text not null default 'ใช้งาน',
  notes text,
  created_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.work_orders (
  id uuid primary key default gen_random_uuid(),
  job_no text unique,
  title text not null,
  work_type text not null default 'บำรุงรักษาตามแผน',
  work_date date not null default current_date,
  team_name text,
  assigned_to uuid references public.profiles(id) on delete set null,
  priority text not null default 'ปกติ',
  status text not null default 'ร่าง',
  description text,
  created_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create sequence if not exists public.work_order_number_seq;
create or replace function public.assign_job_no()
returns trigger language plpgsql as $$
begin
  if new.job_no is null or new.job_no = '' then
    new.job_no := 'BC-' || to_char(coalesce(new.work_date,current_date),'YYYY') || '-' || lpad(nextval('public.work_order_number_seq')::text,5,'0');
  end if;
  return new;
end; $$;
drop trigger if exists set_work_order_no on public.work_orders;
create trigger set_work_order_no before insert on public.work_orders for each row execute function public.assign_job_no();

create table if not exists public.work_order_assets (
  id uuid primary key default gen_random_uuid(),
  work_order_id uuid not null references public.work_orders(id) on delete cascade,
  asset_id uuid not null references public.assets(id) on delete restrict,
  created_at timestamptz not null default now(),
  unique(work_order_id,asset_id)
);

create table if not exists public.inspections (
  id uuid primary key default gen_random_uuid(),
  work_order_id uuid not null references public.work_orders(id) on delete cascade,
  asset_id uuid not null references public.assets(id) on delete restrict,
  phase text not null check (phase in ('before','after')),
  inspected_at timestamptz not null default now(),
  ambient_temp numeric(7,2),
  max_temp numeric(7,2),
  reference_temp numeric(7,2),
  delta_temp numeric(7,2),
  load_percent numeric(7,2),
  voltage numeric(10,2),
  current numeric(10,2),
  condition text not null default 'ปกติ',
  notes text,
  checklist jsonb not null default '{}'::jsonb,
  inspected_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.findings (
  id uuid primary key default gen_random_uuid(),
  work_order_id uuid references public.work_orders(id) on delete set null,
  asset_id uuid not null references public.assets(id) on delete restrict,
  title text not null,
  severity text not null default 'ปานกลาง',
  recommendation text,
  due_date date,
  status text not null default 'รอวางแผน',
  estimated_cost numeric(14,2),
  notes text,
  created_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.inspection_photos (
  id uuid primary key default gen_random_uuid(),
  inspection_id uuid not null references public.inspections(id) on delete cascade,
  storage_path text not null unique,
  file_name text not null,
  category text not null default 'ภาพรวม',
  caption text,
  uploaded_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now()
);

create index if not exists idx_work_orders_date on public.work_orders(work_date desc);
create index if not exists idx_inspections_job on public.inspections(work_order_id);
create index if not exists idx_inspections_asset on public.inspections(asset_id);
create index if not exists idx_findings_status on public.findings(status);
create index if not exists idx_photos_inspection on public.inspection_photos(inspection_id);

-- Keep updated_at current.
create or replace function public.set_updated_at()
returns trigger language plpgsql as $$ begin new.updated_at=now(); return new; end; $$;
do $$ declare t text; begin
  foreach t in array array['profiles','assets','work_orders','inspections','findings'] loop
    execute format('drop trigger if exists set_updated_at on public.%I',t);
    execute format('create trigger set_updated_at before update on public.%I for each row execute function public.set_updated_at()',t);
  end loop;
end $$;

alter table public.profiles enable row level security;
alter table public.assets enable row level security;
alter table public.work_orders enable row level security;
alter table public.work_order_assets enable row level security;
alter table public.inspections enable row level security;
alter table public.findings enable row level security;
alter table public.inspection_photos enable row level security;

-- Profiles: all authenticated team members can view the directory; a user can edit their own basic profile only.
drop policy if exists "profiles read authenticated" on public.profiles;
create policy "profiles read team or self" on public.profiles for select to authenticated using (id=auth.uid() or public.is_workspace_member());
drop policy if exists "profiles update own" on public.profiles;
drop policy if exists "profiles update admin" on public.profiles;
create policy "profiles update admin" on public.profiles for update to authenticated using (public.is_admin()) with check (public.is_admin());

-- Operational records are shared within this single-company workspace.
 do $$ declare t text; begin
  foreach t in array array['assets','work_orders','work_order_assets','inspections','findings','inspection_photos'] loop
    execute format('drop policy if exists "team read %1$s" on public.%1$I',t);
    execute format('create policy "team read %1$s" on public.%1$I for select to authenticated using (public.is_workspace_member())',t);
  end loop;
end $$;

-- Team members can create and update work records. Destructive deletion is limited to managers/admins.
drop policy if exists "assets insert team" on public.assets;
create policy "assets insert team" on public.assets for insert to authenticated with check (public.is_workspace_member());
drop policy if exists "assets update team" on public.assets;
create policy "assets update team" on public.assets for update to authenticated using (public.is_workspace_member()) with check (public.is_workspace_member());
drop policy if exists "assets delete managers" on public.assets;
create policy "assets delete managers" on public.assets for delete to authenticated using (public.is_manager_or_admin());

drop policy if exists "jobs insert team" on public.work_orders;
create policy "jobs insert team" on public.work_orders for insert to authenticated with check (public.is_workspace_member());
drop policy if exists "jobs update team" on public.work_orders;
create policy "jobs update team" on public.work_orders for update to authenticated using (public.is_workspace_member()) with check (public.is_workspace_member());
drop policy if exists "jobs delete managers" on public.work_orders;
create policy "jobs delete managers" on public.work_orders for delete to authenticated using (public.is_manager_or_admin());

drop policy if exists "job assets insert team" on public.work_order_assets;
create policy "job assets insert team" on public.work_order_assets for insert to authenticated with check (public.is_workspace_member());
drop policy if exists "job assets delete managers" on public.work_order_assets;
create policy "job assets delete managers" on public.work_order_assets for delete to authenticated using (public.is_manager_or_admin());

drop policy if exists "inspection insert team" on public.inspections;
create policy "inspection insert team" on public.inspections for insert to authenticated with check (public.is_workspace_member());
drop policy if exists "inspection update team" on public.inspections;
create policy "inspection update team" on public.inspections for update to authenticated using (public.is_workspace_member()) with check (public.is_workspace_member());
drop policy if exists "inspection delete managers" on public.inspections;
create policy "inspection delete managers" on public.inspections for delete to authenticated using (public.is_manager_or_admin() or inspected_by=auth.uid());

drop policy if exists "finding insert team" on public.findings;
create policy "finding insert team" on public.findings for insert to authenticated with check (public.is_workspace_member());
drop policy if exists "finding update team" on public.findings;
create policy "finding update team" on public.findings for update to authenticated using (public.is_workspace_member()) with check (public.is_workspace_member());
drop policy if exists "finding delete managers" on public.findings;
create policy "finding delete managers" on public.findings for delete to authenticated using (public.is_manager_or_admin() or created_by=auth.uid());

drop policy if exists "photo insert team" on public.inspection_photos;
create policy "photo insert team" on public.inspection_photos for insert to authenticated with check (uploaded_by=auth.uid() and public.is_workspace_member());
drop policy if exists "photo update uploader" on public.inspection_photos;
create policy "photo update uploader" on public.inspection_photos for update to authenticated using (public.is_workspace_member() and (uploaded_by=auth.uid() or public.is_manager_or_admin())) with check (public.is_workspace_member() and (uploaded_by=auth.uid() or public.is_manager_or_admin()));
drop policy if exists "photo delete uploader" on public.inspection_photos;
create policy "photo delete uploader" on public.inspection_photos for delete to authenticated using (public.is_workspace_member() and (uploaded_by=auth.uid() or public.is_manager_or_admin()));

-- Private image bucket. Photos are delivered to signed URLs by the frontend.
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values('maintenance-photos','maintenance-photos',false,15728640,array['image/jpeg','image/png','image/webp','image/gif','image/heic'])
on conflict (id) do update set public=false,file_size_limit=15728640,allowed_mime_types=array['image/jpeg','image/png','image/webp','image/gif','image/heic'];
drop policy if exists "team read maintenance photos" on storage.objects;
create policy "team read maintenance photos" on storage.objects for select to authenticated using (bucket_id='maintenance-photos' and public.is_workspace_member());
drop policy if exists "user upload own maintenance photos" on storage.objects;
create policy "user upload own maintenance photos" on storage.objects for insert to authenticated with check (bucket_id='maintenance-photos' and public.is_workspace_member() and (storage.foldername(name))[1]=auth.uid()::text);
drop policy if exists "user update own maintenance photos" on storage.objects;
create policy "user update own maintenance photos" on storage.objects for update to authenticated using (bucket_id='maintenance-photos' and public.is_workspace_member() and ((storage.foldername(name))[1]=auth.uid()::text or public.is_manager_or_admin())) with check (bucket_id='maintenance-photos' and public.is_workspace_member() and ((storage.foldername(name))[1]=auth.uid()::text or public.is_manager_or_admin()));
drop policy if exists "user delete own maintenance photos" on storage.objects;
create policy "user delete own maintenance photos" on storage.objects for delete to authenticated using (bucket_id='maintenance-photos' and public.is_workspace_member() and ((storage.foldername(name))[1]=auth.uid()::text or public.is_manager_or_admin()));

-- IMPORTANT: Promote the first trusted account after its first Google sign-in:
-- The first trusted user must be activated manually after first Google sign-in:
-- update public.profiles set is_active=true, role='admin' where email='YOUR_GOOGLE_EMAIL';
-- New Google accounts are inactive by default and cannot read company data until an admin activates them.


-- =====================================================================
-- BLUECHIPS MAINTENANCE — migration v2
-- รันทั้งไฟล์นี้ใน Supabase → SQL Editor (รันซ้ำได้ ปลอดภัย)
--   1) แก้ "permission denied for table assets"  (GRANT สิทธิ์ตาราง)
--   2) ประวัติการแก้ไขข้อมูล (Audit Trail)
--   3) เพิ่มสมาชิก / กำหนดสิทธิ์จากหน้าเว็บ (member_invites + RPC)
-- ต้องรัน schema.sql (ฉบับเดิม) มาก่อนแล้ว
-- =====================================================================

-- ---------------------------------------------------------------------
-- 2) AUDIT TRAIL
-- ---------------------------------------------------------------------
create table if not exists public.audit_logs (
  id bigint generated always as identity primary key,
  created_at timestamptz not null default now(),
  actor_id uuid,
  actor_email text,
  actor_name text,
  actor_role text,
  table_name text not null,
  record_id text,
  record_label text,
  action text not null check (action in ('INSERT','UPDATE','DELETE')),
  changed_fields text[],
  old_data jsonb,
  new_data jsonb
);
create index if not exists idx_audit_created on public.audit_logs(created_at desc);
create index if not exists idx_audit_record on public.audit_logs(table_name, record_id);
create index if not exists idx_audit_actor on public.audit_logs(actor_id);
alter table public.audit_logs enable row level security;
drop policy if exists "audit read managers" on public.audit_logs;
create policy "audit read managers" on public.audit_logs for select to authenticated using (public.is_manager_or_admin());

create or replace function public.log_audit()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v_old jsonb;
  v_new jsonb;
  v_rec jsonb;
  v_changed text[];
  v_uid uuid := auth.uid();
  v_email text; v_name text; v_role text;
  v_label text;
  v_code text;
begin
  if tg_op = 'INSERT' then
    v_new := to_jsonb(new);
  elsif tg_op = 'UPDATE' then
    v_old := to_jsonb(old);
    v_new := to_jsonb(new);
    select coalesce(array_agg(n.key order by n.key), '{}') into v_changed
      from jsonb_each(v_new) n
      left join jsonb_each(v_old) o on o.key = n.key
     where n.value is distinct from o.value and n.key <> 'updated_at';
    if coalesce(array_length(v_changed, 1), 0) = 0 then
      return new;  -- ไม่มีการเปลี่ยนแปลงจริง (เช่น แค่ updated_at)
    end if;
  else
    v_old := to_jsonb(old);
  end if;

  v_rec := coalesce(v_new, v_old);

  if tg_table_name = 'inspections' then
    select asset_code into v_code from public.assets where id = (v_rec->>'asset_id')::uuid;
    v_label := coalesce(v_code, '—') || ' · ' || case v_rec->>'phase' when 'before' then 'ก่อนปฏิบัติงาน' else 'หลังปฏิบัติงาน' end;
  elsif tg_table_name = 'work_order_assets' then
    select asset_code into v_code from public.assets where id = (v_rec->>'asset_id')::uuid;
    v_label := coalesce((select job_no from public.work_orders where id = (v_rec->>'work_order_id')::uuid), '—') || ' ↔ ' || coalesce(v_code, '—');
  else
    v_label := coalesce(v_rec->>'asset_code', v_rec->>'job_no', v_rec->>'title', v_rec->>'file_name', v_rec->>'email');
  end if;

  if v_uid is not null then
    select email, full_name, role into v_email, v_name, v_role from public.profiles where id = v_uid;
  end if;

  insert into public.audit_logs(actor_id, actor_email, actor_name, actor_role, table_name, record_id, record_label, action, changed_fields, old_data, new_data)
  values (v_uid, v_email, v_name, v_role, tg_table_name, coalesce(v_rec->>'id', v_rec->>'email'), v_label, tg_op, v_changed, v_old, v_new);

  return coalesce(new, old);
end $$;

-- ---------------------------------------------------------------------
-- 3) MEMBER INVITES (เพิ่มสมาชิกจากหน้าเว็บ)
-- ---------------------------------------------------------------------
create table if not exists public.member_invites (
  email text primary key,
  full_name text,
  role text not null default 'technician' check (role in ('admin','manager','supervisor','technician')),
  invited_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  accepted_at timestamptz
);
alter table public.member_invites enable row level security;
drop policy if exists "invites read admin" on public.member_invites;
create policy "invites read admin" on public.member_invites for select to authenticated using (public.is_admin());

-- เมื่อคนที่ถูกเพิ่มไว้ล็อกอิน Google ครั้งแรก ให้ได้บทบาทและเปิดใช้งานทันที
create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  inv public.member_invites%rowtype;
begin
  select * into inv from public.member_invites where lower(email) = lower(new.email) and accepted_at is null limit 1;

  insert into public.profiles(id, email, full_name, avatar_url, role, is_active)
  values (
    new.id, new.email,
    coalesce(inv.full_name, new.raw_user_meta_data->>'full_name', new.raw_user_meta_data->>'name'),
    new.raw_user_meta_data->>'avatar_url',
    coalesce(inv.role, 'technician'),
    inv.email is not null
  )
  on conflict (id) do update set
    email = excluded.email,
    full_name = coalesce(public.profiles.full_name, excluded.full_name),
    avatar_url = coalesce(public.profiles.avatar_url, excluded.avatar_url);

  if inv.email is not null then
    update public.member_invites set accepted_at = now() where email = inv.email;
  end if;
  return new;
end $$;

-- เพิ่มสมาชิกด้วยอีเมล (admin เท่านั้น)
--  • ถ้าเคยล็อกอินแล้ว → ปรับบทบาท + อนุมัติทันที
--  • ถ้ายังไม่เคยล็อกอิน → เก็บเป็นคำเชิญ แล้วอนุมัติอัตโนมัติเมื่อเข้าสู่ระบบครั้งแรก
create or replace function public.admin_add_member(p_email text, p_role text default 'technician', p_full_name text default null)
returns text language plpgsql security definer set search_path = public as $$
declare
  v_email text := lower(trim(p_email));
  v_name text := nullif(trim(coalesce(p_full_name, '')), '');
  v_id uuid;
begin
  if not public.is_admin() then raise exception 'เฉพาะผู้ดูแลระบบเท่านั้นที่เพิ่มสมาชิกได้'; end if;
  if v_email is null or v_email !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then raise exception 'รูปแบบอีเมลไม่ถูกต้อง'; end if;
  if p_role not in ('admin','manager','supervisor','technician') then raise exception 'บทบาทไม่ถูกต้อง'; end if;

  select id into v_id from public.profiles where lower(email) = v_email limit 1;
  if v_id is not null then
    update public.profiles set role = p_role, is_active = true, full_name = coalesce(v_name, full_name) where id = v_id;
    return 'updated';
  end if;

  insert into public.member_invites(email, full_name, role, invited_by)
  values (v_email, v_name, p_role, auth.uid())
  on conflict (email) do update set
    role = excluded.role,
    full_name = coalesce(excluded.full_name, public.member_invites.full_name),
    invited_by = excluded.invited_by,
    accepted_at = null;
  return 'invited';
end $$;

create or replace function public.admin_cancel_invite(p_email text)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'เฉพาะผู้ดูแลระบบเท่านั้น'; end if;
  delete from public.member_invites where lower(email) = lower(trim(p_email)) and accepted_at is null;
end $$;

-- กันไม่ให้ระบบไม่เหลือผู้ดูแลระบบที่ใช้งานได้เลย
create or replace function public.protect_last_admin()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v_demoting boolean := false;
begin
  if old.role = 'admin' and old.is_active then
    if tg_op = 'DELETE' then
      v_demoting := true;
    elsif new.role <> 'admin' or not new.is_active then
      v_demoting := true;
    end if;
  end if;
  if v_demoting and not exists (select 1 from public.profiles where role = 'admin' and is_active and id <> old.id) then
    raise exception 'ต้องมีผู้ดูแลระบบที่ใช้งานอยู่อย่างน้อย 1 คน';
  end if;
  if tg_op = 'DELETE' then return old; end if;
  return new;
end $$;
drop trigger if exists protect_last_admin on public.profiles;
create trigger protect_last_admin before update or delete on public.profiles for each row execute function public.protect_last_admin();

-- ---------------------------------------------------------------------
-- ติดตั้ง audit trigger ให้ทุกตารางหลัก
-- ---------------------------------------------------------------------
do $$ declare t text; begin
  foreach t in array array['assets','work_orders','work_order_assets','inspections','findings','inspection_photos','profiles','member_invites'] loop
    execute format('drop trigger if exists audit_log on public.%I', t);
    execute format('create trigger audit_log after insert or update or delete on public.%I for each row execute function public.log_audit()', t);
  end loop;
end $$;

-- ---------------------------------------------------------------------
-- 1) GRANTS — สาเหตุของ "permission denied for table assets"
--    RLS เป็นเพียงตัวกรองแถว ต้องมี GRANT ระดับตารางให้ role authenticated ก่อน
--    (โปรเจกต์ Supabase ใหม่ ๆ ไม่ได้ให้สิทธิ์ตารางใน schema public อัตโนมัติ)
-- ---------------------------------------------------------------------
grant usage on schema public to authenticated;
grant select, insert, update, delete on all tables in schema public to authenticated;
grant usage, select on all sequences in schema public to authenticated;
grant execute on function public.is_workspace_member(), public.is_manager_or_admin(), public.is_admin() to authenticated;
grant execute on function public.admin_add_member(text, text, text), public.admin_cancel_invite(text) to authenticated;

-- ตารางที่ต้องจำกัดมากกว่าปกติ
revoke insert, update, delete on public.audit_logs from authenticated;       -- แก้/ลบประวัติไม่ได้ (trigger เขียนเท่านั้น)
revoke insert, update, delete on public.member_invites from authenticated;   -- จัดการผ่านฟังก์ชัน admin_* เท่านั้น
revoke insert, delete on public.profiles from authenticated;                 -- profile สร้างโดย trigger ตอนล็อกอินครั้งแรก

-- ผู้ใช้ที่ยังไม่ล็อกอิน (anon) ไม่ต้องเข้าถึงข้อมูลใด ๆ
revoke all on all tables in schema public from anon;
revoke all on all sequences in schema public from anon;

-- ให้ PostgREST โหลด schema ใหม่ทันที
notify pgrst, 'reload schema';
-- ฟังก์ชันสำหรับ "ปลุก" ฐานข้อมูลทุกวัน (กัน Supabase Free หยุดทำงานเมื่อไม่มีการใช้งาน)
-- รันใน Supabase → SQL Editor หนึ่งครั้ง (รันซ้ำได้)
create or replace function public.keepalive()
returns timestamptz language sql stable as $$ select now(); $$;
grant execute on function public.keepalive() to anon, authenticated;
notify pgrst, 'reload schema';
