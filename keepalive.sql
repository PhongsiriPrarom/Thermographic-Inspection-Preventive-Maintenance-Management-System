-- ฟังก์ชันสำหรับ "ปลุก" ฐานข้อมูลทุกวัน (กัน Supabase Free หยุดทำงานเมื่อไม่มีการใช้งาน)
-- รันใน Supabase → SQL Editor หนึ่งครั้ง (รันซ้ำได้)
create or replace function public.keepalive()
returns timestamptz language sql stable as $$ select now(); $$;
grant execute on function public.keepalive() to anon, authenticated;
notify pgrst, 'reload schema';
