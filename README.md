# BLUECHIPS MICROHOUSE — Maintenance Management System

เว็บแอปสำหรับทะเบียนอุปกรณ์ไฟฟ้า (MDB / DB / ตู้ควบคุม / หม้อแปลง), ใบงานบำรุงรักษา, การตรวจสอบก่อน–หลัง, บันทึกอุณหภูมิ, รูปถ่ายหลักฐาน, ประเด็นผิดปกติ/แผนแก้ไข และรายงานสำหรับพิมพ์เป็น PDF

## เทคโนโลยี
- React + Vite
- Supabase Auth (Google OAuth), PostgreSQL + Row Level Security, Supabase Storage (private bucket)
- Deploy ได้บน Cloudflare Pages หรือ static hosting ที่รองรับ Vite

## 1) เตรียม Supabase (แพ็กเกจ Free)
1. สร้าง Project ใหม่ที่ https://supabase.com/ และเก็บ Project URL กับ Publishable key (หรือ legacy anon key) ไว้
2. เปิด **SQL Editor** แล้วรันไฟล์ `supabase/schema.sql` ทั้งไฟล์ เพื่อสร้างตาราง, trigger, policies และ private storage bucket
3. ไปที่ **Authentication → Providers → Google** แล้วเปิด Google provider
4. ใน Google Cloud Console สร้าง OAuth Client ID แบบ Web application:
   - Authorized JavaScript origins: `http://localhost:5173` และ URL เว็บจริงหลัง deploy
   - Authorized redirect URI: คัดลอก Callback URL ที่ Supabase แสดงในหน้า Google provider (รูปแบบ `https://<project-ref>.supabase.co/auth/v1/callback`)
   - นำ Client ID และ Client Secret ไปใส่ใน Supabase Google provider แล้ว Save
5. ไปที่ **Authentication → URL Configuration** ตั้ง Site URL เป็น URL เว็บจริง และเพิ่ม Redirect URLs เช่น `http://localhost:5173/**` และ URL เว็บจริง `https://your-site.vercel.app/**`
6. ผู้ใช้ทุกคนต้องล็อกอิน Google อย่างน้อยหนึ่งครั้ง เพื่อให้ระบบสร้าง profile อัตโนมัติ
7. ผู้ใช้ทุกบัญชีที่ล็อกอินครั้งแรกจะถูกสร้าง profile ด้วยสถานะ `is_active=false` และยังไม่สามารถอ่านข้อมูลบริษัทได้ ให้ตั้งผู้ดูแลระบบคนแรกผ่าน SQL Editor โดยเปลี่ยนอีเมลเป็นบัญชี Google ที่ได้รับอนุญาต:
   ```sql
   update public.profiles set is_active=true, role='admin' where email='your.admin@gmail.com';
   ```
8. หลังจากนั้นผู้ดูแลระบบเข้าสู่เมนู **ทีมงานและสิทธิ์** เพื่ออนุมัติบัญชีพนักงานใหม่ และกำหนดบทบาทได้จากหน้าเว็บ
   บทบาทที่รองรับ: `admin`, `manager`, `supervisor`, `technician`; เฉพาะ `admin` เปลี่ยน role และอนุมัติ/ระงับบัญชีได้ ผู้จัดการและ admin มีสิทธิ์ลบข้อมูลหลักตามนโยบายฐานข้อมูล

> **การจำกัดบัญชีเข้าใช้งาน:** ก่อนเปิดให้ทีมใช้จริง ให้กำหนด Authentication → User Signups / อนุญาตเฉพาะผู้ใช้ที่องค์กรควบคุม หรือเพิ่ม allowlist/domain restriction ที่เหมาะสมกับ Google Workspace ของบริษัท ระบบมีสถานะอนุมัติสมาชิกที่ฐานข้อมูลบังคับด้วย RLS: ผู้ใช้ใหม่จะถูกสร้างเป็น inactive จนกว่า admin จะอนุมัติ แม้ผู้ใช้ภายนอกจะเข้าสู่ระบบ Google ได้ก็ไม่สามารถอ่านข้อมูลบริษัทได้

## อัปเดต v2 (สำคัญ — ต้องรันครั้งเดียว)
รันไฟล์ `supabase/migration_v2.sql` ใน Supabase → SQL Editor (รันซ้ำได้ ปลอดภัย) เพื่อ:
1. **แก้ `permission denied for table assets`** — เพิ่ม GRANT สิทธิ์ตารางให้ role `authenticated` (RLS ยังคุมสิทธิ์รายแถวเหมือนเดิม)
2. เปิดระบบ **ประวัติการแก้ไข (Audit Trail)** — เมนู "ประวัติการแก้ไข" (เฉพาะผู้ดูแลระบบ/ผู้จัดการ)
3. เปิดการ **เพิ่มสมาชิกและกำหนดสิทธิ์จากหน้าเว็บ** — เมนู "ทีมงานและสิทธิ์" → ปุ่ม "เพิ่มสมาชิก"

> ติดตั้งใหม่ทั้งหมด: `schema.sql` ฉบับนี้รวมส่วน v2 ไว้ท้ายไฟล์แล้ว รันไฟล์เดียวจบ

โลโก้/แบรนด์อยู่ที่ `public/brand/` (ตัดจากภาพอาคารโซลาร์รูฟท็อป) หากมีไฟล์ภาพความละเอียดสูงกว่า ให้แทนที่ไฟล์ในโฟลเดอร์นี้ได้เลย

## ปลุก Supabase ทุกวัน (กัน Free plan หยุดทำงาน)
1. รัน `supabase/keepalive.sql` ใน Supabase SQL Editor หนึ่งครั้ง
2. GitHub → Settings → Secrets and variables → Actions → New repository secret เพิ่ม 2 ตัว:
   `SUPABASE_URL` (Project URL) และ `SUPABASE_KEY` (Publishable/anon key)
3. แท็บ Actions → "Supabase keep-alive" → Run workflow เพื่อทดสอบ (ต้องขึ้นสีเขียว) หลังจากนั้นรันเองทุกวัน 09:00 น.
4. ตัวสำรอง: Vercel Cron เรียก `/api/keepalive` ทุกวัน 10:00 น. (ใช้ Environment Variables ที่ตั้งไว้แล้ว ไม่ต้องตั้งเพิ่ม)

## 2) รันบนเครื่อง
ต้องติดตั้ง Node.js รุ่น LTS (แนะนำ Node 20 ขึ้นไป)

```bash
cp .env.example .env
```

แก้ `.env`:

```env
VITE_SUPABASE_URL=https://YOUR_PROJECT.supabase.co
VITE_SUPABASE_PUBLISHABLE_KEY=sb_publishable_YOUR_KEY

# หรือใช้ VITE_SUPABASE_ANON_KEY สำหรับ legacy anon key
```

จากนั้น:

```bash
npm install
npm run dev
```

เปิด `http://localhost:5173`

## 3) อัปโหลดขึ้น GitHub และ Deploy บน Vercel หรือ Cloudflare Pages
1. สร้าง GitHub repository ใหม่
2. แตก ZIP และอัปโหลดไฟล์ทั้งหมดในโฟลเดอร์ `bluechips-maintenance` (ห้ามอัปโหลด `.env`, `.env.local` และ `node_modules`)
3. บน Vercel เลือก **Add New → Project** แล้ว Import GitHub repository นี้
4. ตั้ง Framework Preset เป็น `Vite`, Build Command เป็น `npm run build` และ Output Directory เป็น `dist`
5. ไปที่ **Project → Settings → Environment Variables** แล้วเพิ่มตัวแปรต่อไปนี้ให้ครบ (เลือก Production และ Preview ตามต้องการ):
   - `VITE_SUPABASE_URL` = Project URL จาก Supabase
   - `VITE_SUPABASE_PUBLISHABLE_KEY` = Publishable key จาก Supabase (หรือใช้ `VITE_SUPABASE_ANON_KEY` หากเป็น legacy anon key)
6. กด Save แล้วไปที่ **Deployments** เลือก **Redeploy** deployment ล่าสุด เพื่อให้ Vite นำค่าตัวแปรไปใส่ในไฟล์หน้าเว็บตอน Build (การเพิ่มตัวแปรอย่างเดียวไม่แก้ deployment เก่าที่สร้างไปแล้ว)
7. หากใช้ Cloudflare Pages แทน ให้ตั้ง Build command `npm run build`, Output directory `dist` และเพิ่ม Environment Variables ชื่อเดียวกันใน Production/Preview
8. เพิ่มโดเมนเว็บจริง เช่น `https://your-project.vercel.app` ใน Google Cloud OAuth **Authorized JavaScript origins** และเพิ่ม `https://your-project.vercel.app/**` ใน Supabase **Authentication → URL Configuration → Redirect URLs**. ค่า Authorized redirect URI ใน Google ต้องเป็น Callback URL ที่ Supabase แสดงใน Google provider เท่านั้น

## 4) ข้อจำกัดของแพ็กเกจฟรีที่ต้องทราบ
- Supabase Free ณ วันที่จัดทำเอกสาร: ฐานข้อมูล 500 MB/โปรเจกต์, Storage 1 GB, Egress 5 GB, 50,000 MAU และโปรเจกต์ Free อาจถูก pause เมื่อไม่มีการใช้งานต่อเนื่อง 1 สัปดาห์; ไม่มี automatic backups ใน Free plan โปรดตรวจหน้า Pricing ก่อนเริ่มใช้จริง เพราะโควตาอาจเปลี่ยนได้
- Cloudflare Pages Free: 500 builds/เดือน, build พร้อมกัน 1 รายการ, static files สูงสุด 20,000 ไฟล์/ไซต์ และไฟล์เดี่ยวไม่เกิน 25 MiB
- สำหรับการใช้ในงานบริษัทจริง โดยเฉพาะข้อมูลบำรุงรักษาที่มีความสำคัญ ควรประเมินการใช้ Supabase Pro หรือระบบที่มี backup/retention และนโยบาย IT รองรับ ไม่ควรใช้ Free plan เป็นระบบบันทึกถาวรเพียงแหล่งเดียว

## 5) ลำดับการทำงานแนะนำ
1. สร้างทะเบียนอุปกรณ์และกำหนดรหัสที่ไม่ซ้ำ เช่น `MDB-MAIN-01`, `DB-OFFICE-01`, `TR-01` (ตัวอย่างเท่านั้น ให้บริษัทกำหนดมาตรฐานรหัสจริง)
2. สร้างใบงาน ระบุวันที่ ทีม ผู้รับผิดชอบ และเลือกอุปกรณ์ทุกตัวในชุดงาน
3. ในหน้าใบงาน เพิ่มผลตรวจ **ก่อนปฏิบัติงาน** แยกตามอุปกรณ์ บันทึกค่าอุณหภูมิแวดล้อม, จุดร้อนสูงสุด, จุดอ้างอิง, ΔT, โหลด และหมายเหตุ
4. อัปโหลดภาพโดยเลือกผลตรวจที่สัมพันธ์กัน และเลือกหมวดภาพให้ถูกต้อง เช่น ภาพความร้อน / ก่อน / หลัง / งานแก้ไข
5. หลังดำเนินงาน เพิ่มผลตรวจ **หลังปฏิบัติงาน** และภาพหลักฐานอีกชุดหนึ่ง
6. เพิ่มประเด็นที่ยังไม่แก้ไข พร้อมระดับความรุนแรง ข้อเสนอแนะ กำหนดการและงบประมาณ เพื่อใช้เสนอพิจารณา
7. ไปที่รายงาน เลือกใบงาน แล้วกดพิมพ์ / บันทึก PDF ตรวจสอบข้อมูลและลงนามตามกระบวนการบริษัท

## 6) ข้อมูล รูปภาพ และการแก้ไข
- รูปภาพเก็บใน Supabase Storage bucket ชื่อ `maintenance-photos` ซึ่งตั้งเป็น **private**; หน้าเว็บสร้าง signed URL ชั่วคราวเพื่อแสดงรูป
- ขนาดรูปสูงสุด 15 MB ต่อไฟล์ตามค่า bucket และหน้าเว็บตรวจชนิดไฟล์ภาพ
- แก้ไขรูปได้ทั้งคำอธิบาย/หมวดภาพ หรือเลือกไฟล์ใหม่เพื่อแทนที่ภาพเดิม; ลบรูปจะลบทั้งไฟล์ใน Storage และ record ในฐานข้อมูล
- ฐานข้อมูลมี Foreign Keys: เมื่อลบผลตรวจ รูปที่ผูกกับผลตรวจจะถูกลบ record ตาม cascade แต่ไฟล์ Storage ควรลบผ่านหน้าเว็บก่อนลบผลตรวจ เพื่อไม่ให้มีไฟล์ตกค้าง
- แนะนำให้ผู้ใช้ตรวจสอบรหัสอุปกรณ์ / ช่วงก่อน–หลัง / หมวดภาพก่อนกดบันทึกทุกครั้ง
- ควรตั้งรอบ export/backup ฐานข้อมูลและรูปภาพตามนโยบาย IT ของบริษัท

## 7) ข้อจำกัดของรุ่นเริ่มต้น
- เป็นระบบสำหรับ workspace ของบริษัทเดียว ไม่ใช่ multi-tenant
- สิทธิ์บทบาทมีข้อมูล role และจำกัดการลบระดับฐานข้อมูลสำหรับบางตาราง แต่หน้า UI รุ่นเริ่มต้นยังไม่ได้ซ่อนปุ่มตาม role ทุกกรณี; RLS เป็นตัวบังคับจริง
- หน้ารายงานเป็นรายงานสรุปจากข้อมูลที่กรอก ไม่ใช่การวิเคราะห์ภาพ thermal อัตโนมัติ และไม่ตัดสินเกณฑ์อุณหภูมิแทนวิศวกร
- การตรวจวัดต้องระบุสภาวะโหลด, emissivity, ระยะ/มุม, สภาพแวดล้อมและจุดอ้างอิงตามวิธีปฏิบัติของหน่วยงาน รายงานต้องผ่านการทวนสอบก่อนส่งมอบ
- รุ่นนี้รองรับการเพิ่ม/แก้ไขข้อมูล inspection และ finding, แก้ไขรายละเอียดทะเบียนอุปกรณ์ และเพิ่ม/แก้ไข/แทนที่/ลบรูป; การแก้ไขใบงานโดยตรงและการลบผลตรวจจากหน้าจอยังเป็นส่วนขยายที่ควรทำในรุ่นถัดไป

## 8) ความปลอดภัยและงานไฟฟ้า
ระบบนี้เป็นเครื่องมือจัดการข้อมูล ไม่ใช่ระบบอนุมัติใบอนุญาตทำงาน ไม่ใช่ระบบ LOTO และไม่สามารถรับรองความปลอดภัยของการทำงานไฟฟ้าได้ ต้องปฏิบัติตามมาตรฐานและขั้นตอนของบริษัท รวมถึงการตัดแยกแหล่งจ่าย/ตรวจสอบ absence of voltage โดยผู้มีคุณสมบัติตามข้อกำหนดก่อนเปิดตู้หรือสัมผัสอุปกรณ์

## โครงสร้าง
```text
src/                 React application
  main.jsx           UI + workflow
  style.css          Responsive styling
  supabase.js        Supabase client
supabase/schema.sql  Database schema, RLS, Storage policies
.env.example         Environment variable template
public-site-reference.jpg  ภาพสถานที่ที่ผู้ใช้แนบมา (ใช้เป็นข้อมูลอ้างอิง)
```
