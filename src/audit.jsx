import React, { useCallback, useEffect, useMemo, useState } from 'react';
import { ChevronDown, Download, History, RefreshCw, Search } from 'lucide-react';
import { supabase } from './supabase';
import { fmtDT, friendlyError, roleLabel, toast } from './common';
import { Empty, PageHeading } from './ui';

const TABLES = {
  assets: 'ทะเบียนอุปกรณ์', work_orders: 'ใบงาน', work_order_assets: 'อุปกรณ์ในใบงาน', inspections: 'ผลตรวจ',
  findings: 'ประเด็น/แผนแก้ไข', inspection_photos: 'รูปภาพ', profiles: 'สมาชิก/สิทธิ์', member_invites: 'คำเชิญสมาชิก',
};
const ACTIONS = { INSERT: ['เพิ่ม', 'add'], UPDATE: ['แก้ไข', 'edit'], DELETE: ['ลบ', 'del'] };
const FIELDS = {
  asset_code: 'รหัสอุปกรณ์', name: 'ชื่อ', asset_type: 'ประเภท', location: 'ตำแหน่ง', room: 'ห้อง', manufacturer: 'ผู้ผลิต', model: 'รุ่น', serial_no: 'Serial',
  voltage: 'แรงดัน', capacity: 'พิกัด', status: 'สถานะ', notes: 'หมายเหตุ', job_no: 'เลขที่ใบงาน', title: 'หัวข้อ', work_type: 'ประเภทงาน', work_date: 'วันที่ปฏิบัติงาน',
  team_name: 'ทีม', assigned_to: 'ผู้รับผิดชอบ', priority: 'ความสำคัญ', description: 'รายละเอียด', work_order_id: 'ใบงาน', asset_id: 'อุปกรณ์', phase: 'ช่วงตรวจ',
  inspected_at: 'เวลาตรวจ', ambient_temp: 'อุณหภูมิแวดล้อม', max_temp: 'อุณหภูมิสูงสุด', reference_temp: 'อุณหภูมิอ้างอิง', delta_temp: 'ΔT', load_percent: 'โหลด %',
  current: 'กระแส', condition: 'สภาพ', checklist: 'เช็กลิสต์', inspected_by: 'ผู้ตรวจ', severity: 'ความรุนแรง', recommendation: 'ข้อเสนอแนะ', due_date: 'กำหนดการ',
  estimated_cost: 'งบประมาณ', created_by: 'ผู้สร้าง', inspection_id: 'ผลตรวจ', storage_path: 'ไฟล์', file_name: 'ชื่อไฟล์', category: 'ประเภทภาพ', caption: 'คำอธิบายภาพ',
  uploaded_by: 'ผู้อัปโหลด', email: 'อีเมล', full_name: 'ชื่อ-สกุล', role: 'บทบาท', is_active: 'เปิดใช้งาน', avatar_url: 'รูปโปรไฟล์', invited_by: 'ผู้เชิญ', accepted_at: 'เข้าสู่ระบบครั้งแรก',
};
const HIDE = new Set(['created_at', 'updated_at', 'id']);

export default function AuditPage({ assets, jobs, profiles }) {
  const [rows, setRows] = useState([]);
  const [loading, setLoading] = useState(true);
  const [limit, setLimit] = useState(200);
  const [f, setF] = useState({ table: '', action: '', actor: '', from: '', to: '', q: '' });
  const [open, setOpen] = useState(null);

  const load = useCallback(async () => {
    setLoading(true);
    try {
      let qb = supabase.from('audit_logs').select('*').order('created_at', { ascending: false }).limit(limit);
      if (f.table) qb = qb.eq('table_name', f.table);
      if (f.action) qb = qb.eq('action', f.action);
      if (f.actor) qb = qb.eq('actor_id', f.actor);
      if (f.from) qb = qb.gte('created_at', new Date(f.from + 'T00:00:00').toISOString());
      if (f.to) qb = qb.lte('created_at', new Date(f.to + 'T23:59:59').toISOString());
      const { data, error } = await qb;
      if (error) throw error;
      setRows(data || []);
    } catch (e) { toast(friendlyError(e)); }
    finally { setLoading(false); }
  }, [limit, f.table, f.action, f.actor, f.from, f.to]);
  useEffect(() => { load(); }, [load]);

  const refs = useMemo(() => ({
    asset: new Map(assets.map(a => [a.id, a.asset_code])),
    job: new Map(jobs.map(j => [j.id, j.job_no || j.title])),
    user: new Map(profiles.map(p => [p.id, p.full_name || p.email])),
  }), [assets, jobs, profiles]);

  const show = (k, v) => {
    if (v === null || v === undefined || v === '') return '—';
    if (typeof v === 'boolean') return v ? 'ใช่' : 'ไม่';
    if (k === 'asset_id') return refs.asset.get(v) || v;
    if (k === 'work_order_id') return refs.job.get(v) || v;
    if (['assigned_to', 'created_by', 'inspected_by', 'uploaded_by', 'invited_by'].includes(k)) return refs.user.get(v) || v;
    if (k === 'role') return roleLabel(v);
    if (k === 'phase') return v === 'before' ? 'ก่อนปฏิบัติงาน' : 'หลังปฏิบัติงาน';
    if (k === 'checklist') { const n = Object.values(v || {}).filter(Boolean).length; return `ติ๊กแล้ว ${n} รายการ`; }
    if (typeof v === 'object') return JSON.stringify(v);
    if (/^\d{4}-\d{2}-\d{2}T/.test(String(v))) return fmtDT(v);
    const s = String(v); return s.length > 90 ? s.slice(0, 90) + '…' : s;
  };

  const visible = rows.filter(r => !f.q || [r.record_label, r.actor_name, r.actor_email, TABLES[r.table_name]].join(' ').toLowerCase().includes(f.q.toLowerCase()));

  function exportCSV() {
    const out = [['เวลา', 'ผู้ดำเนินการ', 'อีเมล', 'การกระทำ', 'ข้อมูล', 'รายการ', 'ฟิลด์ที่เปลี่ยน', 'รายละเอียด'],
      ...visible.map(r => [fmtDT(r.created_at), r.actor_name || '', r.actor_email || '', ACTIONS[r.action][0], TABLES[r.table_name] || r.table_name, r.record_label || '',
        (r.changed_fields || []).map(k => FIELDS[k] || k).join(' | '),
        r.action === 'UPDATE' ? (r.changed_fields || []).map(k => `${FIELDS[k] || k}: ${show(k, r.old_data?.[k])} → ${show(k, r.new_data?.[k])}`).join(' | ') : ''])];
    const csv = '\ufeff' + out.map(r => r.map(v => '"' + String(v ?? '').replaceAll('"', '""') + '"').join(',')).join('\n');
    const a = document.createElement('a'); a.href = URL.createObjectURL(new Blob([csv], { type: 'text/csv;charset=utf-8' })); a.download = 'audit-trail.csv'; a.click(); URL.revokeObjectURL(a.href);
  }

  return <>
    <PageHeading eyebrow="AUDIT TRAIL" title="ประวัติการแก้ไขข้อมูล" desc="บันทึกอัตโนมัติว่าใครเพิ่ม แก้ไข หรือลบอะไร เมื่อไร — ผู้ใช้แก้ไขหรือลบประวัติเหล่านี้ไม่ได้">
      <button className="btn secondary" onClick={load}><RefreshCw size={16} /> รีเฟรช</button>
      <button className="btn secondary" onClick={exportCSV}><Download size={16} /> ส่งออก CSV</button>
    </PageHeading>

    <div className="audit-filters">
      <div className="search"><Search size={17} /><input value={f.q} onChange={e => setF({ ...f, q: e.target.value })} placeholder="ค้นหารายการ ชื่อผู้ใช้ อีเมล…" /></div>
      <select value={f.table} onChange={e => setF({ ...f, table: e.target.value })}><option value="">ทุกข้อมูล</option>{Object.entries(TABLES).map(([k, v]) => <option key={k} value={k}>{v}</option>)}</select>
      <select value={f.action} onChange={e => setF({ ...f, action: e.target.value })}><option value="">ทุกการกระทำ</option>{Object.entries(ACTIONS).map(([k, v]) => <option key={k} value={k}>{v[0]}</option>)}</select>
      <select value={f.actor} onChange={e => setF({ ...f, actor: e.target.value })}><option value="">ทุกผู้ใช้</option>{profiles.map(p => <option key={p.id} value={p.id}>{p.full_name || p.email}</option>)}</select>
      <label className="date-f">ตั้งแต่ <input type="date" value={f.from} onChange={e => setF({ ...f, from: e.target.value })} /></label>
      <label className="date-f">ถึง <input type="date" value={f.to} onChange={e => setF({ ...f, to: e.target.value })} /></label>
    </div>

    <div className="panel table-wrap">
      <table className="audit-table"><thead><tr><th>เวลา</th><th>ผู้ดำเนินการ</th><th>การกระทำ</th><th>ข้อมูล</th><th>รายการ</th><th>สิ่งที่เปลี่ยน</th><th></th></tr></thead>
        <tbody>{visible.map(r => {
          const [al, ac] = ACTIONS[r.action]; const isOpen = open === r.id;
          const ch = (r.changed_fields || []).filter(k => !HIDE.has(k));
          return <React.Fragment key={r.id}>
            <tr className={isOpen ? 'open' : ''} onClick={() => setOpen(isOpen ? null : r.id)}>
              <td className="nowrap">{fmtDT(r.created_at)}</td>
              <td><b>{r.actor_name || r.actor_email || 'ระบบ / SQL Editor'}</b><small className="sub">{r.actor_email && r.actor_name ? r.actor_email : ''}{r.actor_role ? ` · ${roleLabel(r.actor_role)}` : ''}</small></td>
              <td><span className={`act ${ac}`}>{al}</span></td>
              <td>{TABLES[r.table_name] || r.table_name}</td>
              <td><b className="code">{r.record_label || '—'}</b></td>
              <td className="wrap-cell">{r.action === 'UPDATE'
                ? ch.slice(0, 3).map(k => <div className="chg" key={k}><span>{FIELDS[k] || k}</span> {show(k, r.old_data?.[k])} <i>→</i> <b>{show(k, r.new_data?.[k])}</b></div>)
                : <span className="muted">{r.action === 'INSERT' ? 'สร้างรายการใหม่' : 'ลบรายการ'}</span>}
                {r.action === 'UPDATE' && ch.length > 3 && <small className="sub">และอีก {ch.length - 3} ฟิลด์</small>}</td>
              <td><ChevronDown size={16} className={`chev ${isOpen ? 'up' : ''}`} /></td>
            </tr>
            {isOpen && <tr className="detail-row"><td colSpan={7}>
              <div className="diff">
                {(r.action === 'UPDATE' ? ch : Object.keys(r.new_data || r.old_data || {}).filter(k => !HIDE.has(k))).map(k => {
                  const o = r.old_data?.[k], n = r.new_data?.[k];
                  if (r.action !== 'UPDATE' && (o ?? n) == null) return null;
                  return <div key={k} className="diff-line"><span className="k">{FIELDS[k] || k}</span>
                    {r.action === 'UPDATE' ? <><span className="o">{show(k, o)}</span><i>→</i><span className="n">{show(k, n)}</span></> : <span className={r.action === 'DELETE' ? 'o' : 'n'}>{show(k, r.action === 'DELETE' ? o : n)}</span>}</div>;
                })}
              </div>
            </td></tr>}
          </React.Fragment>;
        })}</tbody></table>
      {loading && <div className="center-inline"><div className="spinner" /> กำลังโหลดประวัติ…</div>}
      {!loading && !visible.length && <Empty text="ยังไม่มีประวัติตามตัวกรองนี้ — ประวัติจะเริ่มบันทึกหลังรัน migration_v2.sql" />}
    </div>
    {rows.length >= limit && <div className="load-more"><button className="btn secondary" onClick={() => setLimit(limit + 200)}><History size={16} /> โหลดประวัติเพิ่มอีก 200 รายการ</button></div>}
  </>;
}
