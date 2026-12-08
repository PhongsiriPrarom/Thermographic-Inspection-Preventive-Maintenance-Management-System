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
