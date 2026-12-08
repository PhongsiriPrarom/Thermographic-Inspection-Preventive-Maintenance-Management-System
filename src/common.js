export const fmt = d => d ? new Date(d).toLocaleDateString('th-TH',{year:'numeric',month:'short',day:'numeric'}) : '—';
export const fmtDT = d => d ? new Date(d).toLocaleString('th-TH',{year:'numeric',month:'short',day:'numeric',hour:'2-digit',minute:'2-digit',second:'2-digit'}) : '—';
export const toast = msg => window.dispatchEvent(new CustomEvent('app-toast',{detail:msg}));
export const ROLES = [
  {id:'admin',label:'ผู้ดูแลระบบ'},
  {id:'manager',label:'ผู้จัดการ'},
  {id:'supervisor',label:'หัวหน้าชุด'},
  {id:'technician',label:'ช่างผู้ปฏิบัติงาน'},
];
export const roleLabel = r => (ROLES.find(x=>x.id===r)||ROLES[3]).label;
// แปลงข้อความ error ของฐานข้อมูลให้คนทั่วไปเข้าใจ และบอกวิธีแก้
export function friendlyError(e){
  const m = (e && e.message) || String(e||'');
  if(/permission denied for (table|relation|sequence|function)/i.test(m))
    return m+' — ฐานข้อมูลยังไม่ได้ตั้งสิทธิ์ตาราง (GRANT) ให้ผู้ดูแลระบบรันไฟล์ supabase/migration_v2.sql ใน Supabase SQL Editor หนึ่งครั้ง';
  return m;
}
