import React, { useMemo, useState } from 'react';
import { Check, Mail, Pencil, Search, ShieldCheck, UserCheck, UserMinus, UserPlus, Users, X } from 'lucide-react';
import { supabase } from './supabase';
import { fmt, friendlyError, ROLES, roleLabel, toast } from './common';
import { Empty, Field, Modal, PageHeading } from './ui';

const ROLE_DESC = {
  admin: 'จัดการสมาชิกและสิทธิ์ ดูประวัติการแก้ไข ลบข้อมูลหลักได้ทั้งหมด',
  manager: 'ดูประวัติการแก้ไข และลบข้อมูลหลักได้ (จัดการสมาชิกไม่ได้)',
  supervisor: 'สร้าง/แก้ไขอุปกรณ์ ใบงาน ผลตรวจ รูป และประเด็น',
  technician: 'สร้าง/แก้ไขผลตรวจ รูป และประเด็นในงานที่ปฏิบัติ',
};
const MATRIX = [
  ['ดูข้อมูลอุปกรณ์ ใบงาน ผลตรวจ รายงาน', [1, 1, 1, 1]],
  ['เพิ่ม / แก้ไข อุปกรณ์ ใบงาน ผลตรวจ ประเด็น รูป', [1, 1, 1, 1]],
  ['ลบรูป / ผลตรวจ / ประเด็น ที่ตนเองสร้าง', [1, 1, 1, 1]],
  ['ลบข้อมูลหลักของผู้อื่น (อุปกรณ์ ใบงาน ฯลฯ)', [1, 1, 0, 0]],
  ['ดูประวัติการแก้ไข (Audit Trail)', [1, 1, 0, 0]],
  ['เพิ่มสมาชิก / เปลี่ยนบทบาท / ระงับบัญชี', [1, 0, 0, 0]],
];

export default function TeamPage({ me, profiles, invites, onReload }) {
  const isAdmin = me?.role === 'admin';
  const [q, setQ] = useState('');
  const [modal, setModal] = useState(null); // {type:'add'} | {type:'edit', member}
  const [busy, setBusy] = useState(false);
  const list = useMemo(() => profiles.filter(p => [p.full_name, p.email, roleLabel(p.role)].join(' ').toLowerCase().includes(q.toLowerCase())), [profiles, q]);
  const pendingInvites = invites.filter(i => !i.accepted_at);
  const stats = {
    total: profiles.length,
    active: profiles.filter(p => p.is_active).length,
    waiting: profiles.filter(p => !p.is_active).length + pendingInvites.length,
    admins: profiles.filter(p => p.role === 'admin' && p.is_active).length,
  };

  async function run(fn, okMsg) {
    setBusy(true);
    try { await fn(); if (okMsg) toast(okMsg); setModal(null); await onReload(); }
    catch (e) { toast(friendlyError(e)); }
    finally { setBusy(false); }
  }
  const setActive = (p, v) => run(async () => { const { error } = await supabase.from('profiles').update({ is_active: v }).eq('id', p.id); if (error) throw error; }, v ? 'อนุมัติบัญชีแล้ว' : 'ระงับบัญชีแล้ว');
  const cancelInvite = i => confirm(`ยกเลิกคำเชิญของ ${i.email}?`) && run(async () => { const { error } = await supabase.rpc('admin_cancel_invite', { p_email: i.email }); if (error) throw error; }, 'ยกเลิกคำเชิญแล้ว');

  return <>
    <PageHeading eyebrow="TEAM & ACCESS" title="ทีมงานและสิทธิ์การใช้งาน" desc="เพิ่มสมาชิก เปลี่ยนบทบาท อนุมัติหรือระงับบัญชี ได้จากหน้านี้ทั้งหมด">
      {isAdmin && <button className="btn primary" onClick={() => setModal({ type: 'add' })}><UserPlus size={17} /> เพิ่มสมาชิก</button>}
    </PageHeading>

    <div className="stat-grid">
      {[['สมาชิกทั้งหมด', stats.total, <Users />], ['ใช้งานได้', stats.active, <UserCheck />], ['รออนุมัติ / รอเข้าสู่ระบบ', stats.waiting, <Mail />, true], ['ผู้ดูแลระบบ', stats.admins, <ShieldCheck />]].map(([l, v, ic, w]) =>
        <div className="stat-card" key={l}><div className={`stat-icon ${w ? 'warn' : ''}`}>{ic}</div><div><div className="stat-label">{l}</div><div className="stat-value">{v}</div></div></div>)}
    </div>

    {!isAdmin && <div className="notice"><ShieldCheck size={18} /> คุณดูรายชื่อสมาชิกได้ แต่การเพิ่มสมาชิกและเปลี่ยนสิทธิ์ทำได้เฉพาะผู้ดูแลระบบ</div>}

    {pendingInvites.length > 0 && <section className="panel section-panel">
      <div className="panel-head"><div><h3>คำเชิญที่รอเข้าสู่ระบบ ({pendingInvites.length})</h3><p>เมื่อบุคคลเหล่านี้ล็อกอินด้วย Google ครั้งแรก ระบบจะอนุมัติและกำหนดบทบาทให้อัตโนมัติ</p></div></div>
      <div className="table-wrap"><table><thead><tr><th>อีเมล</th><th>ชื่อ</th><th>บทบาท</th><th>เพิ่มเมื่อ</th><th></th></tr></thead>
        <tbody>{pendingInvites.map(i => <tr key={i.email}><td><b>{i.email}</b></td><td>{i.full_name || '—'}</td><td><span className="role-pill">{roleLabel(i.role)}</span></td><td>{fmt(i.created_at)}</td>
          <td>{isAdmin && <button className="btn secondary small-btn" disabled={busy} onClick={() => cancelInvite(i)}><X size={14} /> ยกเลิกคำเชิญ</button>}</td></tr>)}</tbody></table></div>
    </section>}

    <div className="toolbar" style={{ marginTop: 18 }}>
      <div className="search"><Search size={17} /><input value={q} onChange={e => setQ(e.target.value)} placeholder="ค้นหาชื่อ อีเมล หรือบทบาท…" /></div>
      <span className="muted">{list.length} บัญชี</span>
    </div>
    <div className="panel table-wrap">
      <table><thead><tr><th>ชื่อผู้ใช้</th><th>อีเมล</th><th>บทบาท</th><th>สถานะบัญชี</th><th>วันที่เข้าร่วม</th><th>จัดการ</th></tr></thead>
        <tbody>{list.map(p => <tr key={p.id}>
          <td><div className="member-cell"><div className="avatar small">{(p.full_name || p.email || 'U').slice(0, 1).toUpperCase()}</div><b>{p.full_name || '—'}</b>{p.id === me?.id && <span className="me-tag">คุณ</span>}</div></td>
          <td>{p.email || '—'}</td>
          <td><span className={`role-pill r-${p.role}`}>{roleLabel(p.role)}</span></td>
          <td><span className={`status ${p.is_active ? 'done' : 'pending'}`}>{p.is_active ? 'อนุมัติแล้ว' : 'รออนุมัติ'}</span></td>
          <td>{fmt(p.created_at)}</td>
          <td>{isAdmin ? <div className="member-actions">
            {!p.is_active && <button className="btn primary small-btn" disabled={busy} onClick={() => setActive(p, true)}><Check size={14} /> อนุมัติ</button>}
            <button className="btn secondary small-btn" onClick={() => setModal({ type: 'edit', member: p })}><Pencil size={14} /> แก้ไขสิทธิ์</button>
            {p.is_active && p.id !== me.id && <button className="btn secondary small-btn danger" disabled={busy} onClick={() => confirm(`ระงับบัญชีของ ${p.full_name || p.email}?`) && setActive(p, false)}><UserMinus size={14} /> ระงับ</button>}
          </div> : '—'}</td>
        </tr>)}</tbody></table>
      {!list.length && <Empty text="ไม่พบสมาชิก" />}
    </div>

    <section className="panel section-panel">
      <div className="panel-head"><div><h3>สิทธิ์ของแต่ละบทบาท</h3><p>สิทธิ์เหล่านี้บังคับที่ฐานข้อมูล (Row Level Security) ไม่ใช่แค่ซ่อนปุ่มในหน้าเว็บ</p></div></div>
      <div className="table-wrap"><table className="matrix"><thead><tr><th>ความสามารถ</th>{ROLES.map(r => <th key={r.id} className="c">{r.label}</th>)}</tr></thead>
        <tbody>{MATRIX.map(([label, v]) => <tr key={label}><td>{label}</td>{v.map((x, i) => <td className="c" key={i}>{x ? <Check size={16} className="yes" /> : <span className="no">—</span>}</td>)}</tr>)}</tbody></table></div>
    </section>

    {modal?.type === 'add' && <AddMember busy={busy} onClose={() => setModal(null)} onSubmit={f => run(async () => {
      const { data, error } = await supabase.rpc('admin_add_member', { p_email: f.email, p_role: f.role, p_full_name: f.name || null });
      if (error) throw error;
      toast(data === 'updated' ? 'บัญชีนี้เคยเข้าสู่ระบบแล้ว — อัปเดตบทบาทและอนุมัติเรียบร้อย' : 'เพิ่มสมาชิกแล้ว — จะได้สิทธิ์ทันทีเมื่อล็อกอินด้วย Google ครั้งแรก');
    })} />}
    {modal?.type === 'edit' && <EditMember busy={busy} member={modal.member} isSelf={modal.member.id === me.id} onClose={() => setModal(null)} onSubmit={f => run(async () => {
      const { error } = await supabase.from('profiles').update({ full_name: f.name || null, role: f.role, is_active: f.active }).eq('id', modal.member.id);
      if (error) throw error;
    }, 'บันทึกการเปลี่ยนแปลงแล้ว')} />}
  </>;
}

function RolePicker({ value, onChange, disabled }) {
  return <div className="role-picker">{ROLES.map(r => <label key={r.id} className={`${value === r.id ? 'on' : ''} ${disabled ? 'dis' : ''}`}>
    <input type="radio" name="role" disabled={disabled} checked={value === r.id} onChange={() => onChange(r.id)} />
    <b>{r.label}</b><small>{ROLE_DESC[r.id]}</small></label>)}</div>;
}

function AddMember({ onClose, onSubmit, busy }) {
  const [f, setF] = useState({ email: '', name: '', role: 'technician' });
  return <Modal title="เพิ่มสมาชิกใหม่" onClose={onClose}>
    <form className="form-grid" onSubmit={e => { e.preventDefault(); onSubmit(f); }}>
      <Field label="อีเมล Google ของสมาชิก" required wide><input type="email" required autoFocus value={f.email} onChange={e => setF({ ...f, email: e.target.value })} placeholder="name@gmail.com" /></Field>
      <Field label="ชื่อ-สกุล (ไม่บังคับ)" wide><input value={f.name} onChange={e => setF({ ...f, name: e.target.value })} placeholder="ใช้ชื่อจาก Google หากเว้นว่าง" /></Field>
      <Field label="บทบาท" wide><RolePicker value={f.role} onChange={role => setF({ ...f, role })} /></Field>
      <div className="notice wide-notice"><ShieldCheck size={16} /> สมาชิกต้องล็อกอินด้วยบัญชี Google ที่ตรงกับอีเมลนี้ ระบบจะอนุมัติให้อัตโนมัติ ไม่ต้องรอแอดมินกดซ้ำ</div>
      <div className="form-actions"><button type="button" className="btn secondary" onClick={onClose}>ยกเลิก</button><button className="btn primary" disabled={busy}>{busy ? 'กำลังบันทึก…' : 'เพิ่มสมาชิก'}</button></div>
    </form></Modal>;
}

function EditMember({ member, isSelf, onClose, onSubmit, busy }) {
  const [f, setF] = useState({ name: member.full_name || '', role: member.role, active: member.is_active });
  return <Modal title={`แก้ไขสิทธิ์ — ${member.email || member.full_name}`} onClose={onClose}>
    <form className="form-grid" onSubmit={e => { e.preventDefault(); onSubmit(f); }}>
      <Field label="ชื่อ-สกุล" wide><input value={f.name} onChange={e => setF({ ...f, name: e.target.value })} /></Field>
      <Field label="บทบาท" wide><RolePicker value={f.role} onChange={role => setF({ ...f, role })} /></Field>
      <Field label="สถานะบัญชี" wide>
        <label className="switch-row"><input type="checkbox" checked={f.active} disabled={isSelf} onChange={e => setF({ ...f, active: e.target.checked })} /><span>{f.active ? 'เปิดใช้งาน — เข้าถึงข้อมูลบริษัทได้' : 'ระงับ — เข้าสู่ระบบได้แต่มองไม่เห็นข้อมูล'}</span></label>
      </Field>
      {isSelf && <div className="notice wide-notice"><ShieldCheck size={16} /> นี่คือบัญชีของคุณเอง: ระบบไม่ให้ระงับตัวเอง และต้องมีผู้ดูแลระบบที่ใช้งานอยู่อย่างน้อย 1 คนเสมอ</div>}
      <div className="form-actions"><button type="button" className="btn secondary" onClick={onClose}>ยกเลิก</button><button className="btn primary" disabled={busy}>{busy ? 'กำลังบันทึก…' : 'บันทึก'}</button></div>
    </form></Modal>;
}
