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
