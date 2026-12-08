import React, { useMemo, useState } from 'react';
import { AlertTriangle, Camera, CheckCircle2, Thermometer, XCircle } from 'lucide-react';
import { fmt } from './common';
import { Empty } from './ui';

/**
 * ตรวจอัตโนมัติว่าอุปกรณ์แต่ละตัวในใบงานมี "ผลตรวจ" และ "รูปถ่าย" ทั้งก่อนและหลังครบหรือไม่
 * - links        : work_order_assets (ใบงาน ↔ อุปกรณ์)
 * - inspections  : ผลตรวจ (มี phase = before/after)
 * - photos       : รูป (ผูกกับผลตรวจผ่าน inspection_id)
 * ครบถ้วน = มี 4 อย่าง: ผลตรวจก่อน, รูปก่อน, ผลตรวจหลัง, รูปหลัง
 */
export function computeCompleteness({ jobs, links, assets, inspections, photos }) {
  const insById = new Map(inspections.map(i => [i.id, i]));
  const insCount = {}, photoCount = {};
  inspections.forEach(i => { const k = `${i.work_order_id}|${i.asset_id}|${i.phase}`; insCount[k] = (insCount[k] || 0) + 1; });
  photos.forEach(p => {
    const i = insById.get(p.inspection_id); if (!i) return;
    const k = `${i.work_order_id}|${i.asset_id}|${i.phase}`; photoCount[k] = (photoCount[k] || 0) + 1;
  });
  const jobMap = new Map(jobs.map(j => [j.id, j]));
  const assetMap = new Map(assets.map(a => [a.id, a]));
  return links
    .filter(l => jobMap.has(l.work_order_id) && assetMap.has(l.asset_id))
    .map(l => {
      const base = `${l.work_order_id}|${l.asset_id}`;
      const r = {
        key: base, job: jobMap.get(l.work_order_id), asset: assetMap.get(l.asset_id),
        beforeIns: insCount[base + '|before'] || 0, beforePhotos: photoCount[base + '|before'] || 0,
        afterIns: insCount[base + '|after'] || 0, afterPhotos: photoCount[base + '|after'] || 0,
      };
      r.missing = [];
      if (!r.beforeIns) r.missing.push('ผลตรวจก่อน');
      if (!r.beforePhotos) r.missing.push('รูปก่อน');
      if (!r.afterIns) r.missing.push('ผลตรวจหลัง');
      if (!r.afterPhotos) r.missing.push('รูปหลัง');
      r.complete = r.missing.length === 0;
      return r;
    });
}

export function summarize(rows) {
  const total = rows.length, complete = rows.filter(r => r.complete).length;
  return { total, complete, incomplete: total - complete, pct: total ? Math.round((complete / total) * 100) : 0 };
}

// ข้อความเตือนสำหรับ confirm() ก่อนปิดงาน
export function incompleteMessage(rows) {
  const bad = rows.filter(r => !r.complete);
  if (!rows.length) return 'ใบงานนี้ยังไม่มีอุปกรณ์ในชุดงาน';
  if (!bad.length) return '';
  return 'ยังมีอุปกรณ์ที่ข้อมูลไม่ครบ ' + bad.length + ' จาก ' + rows.length + ' รายการ:\n' +
    bad.slice(0, 8).map(r => `• ${r.asset.asset_code}: ขาด ${r.missing.join(', ')}`).join('\n') +
    (bad.length > 8 ? `\n… และอีก ${bad.length - 8} รายการ` : '');
}

function Cell({ ins, photos }) {
  return <div className="cm-cell">
    <span className={`cm-pill ${ins ? 'ok' : 'no'}`} title="ผลตรวจ">{ins ? <CheckCircle2 size={13} /> : <XCircle size={13} />}<Thermometer size={12} /> {ins ? `${ins}` : 'ไม่มี'}</span>
    <span className={`cm-pill ${photos ? 'ok' : 'no'}`} title="รูปถ่าย">{photos ? <CheckCircle2 size={13} /> : <XCircle size={13} />}<Camera size={12} /> {photos ? `${photos}` : 'ไม่มี'}</span>
  </div>;
}

/**
 * แผงความครบถ้วน — ใช้ทั้งใน Dashboard (เลือกใบงานได้) และหน้ารายละเอียดใบงาน (jobId ล็อกไว้)
 */
export function CompletenessPanel({ rows, jobs, jobId = null, onOpenJob, title = 'ความครบถ้วนของงานตรวจ ก่อน–หลัง', subtitle = 'ตรวจอัตโนมัติรายอุปกรณ์ในแต่ละใบงาน: ผลตรวจและรูปถ่ายทั้งก่อนและหลังปฏิบัติงาน' }) {
  const [jobFilter, setJobFilter] = useState('active');
  const [show, setShow] = useState('all');
  const scoped = useMemo(() => {
    if (jobId) return rows.filter(r => r.job.id === jobId);
    if (jobFilter === 'active') return rows.filter(r => r.job.status !== 'ยกเลิก');
    if (jobFilter === 'all') return rows;
    return rows.filter(r => r.job.id === jobFilter);
  }, [rows, jobId, jobFilter]);
  const s = summarize(scoped);
  const list = useMemo(() => {
    const f = scoped.filter(r => show === 'all' || (show === 'incomplete' ? !r.complete : r.complete));
    return [...f].sort((a, b) => (a.complete - b.complete) || a.asset.asset_code.localeCompare(b.asset.asset_code) || String(b.job.work_date).localeCompare(String(a.job.work_date)));
  }, [scoped, show]);
  const photoBefore = scoped.filter(r => r.beforePhotos).length, photoAfter = scoped.filter(r => r.afterPhotos).length;

  return <section className="panel section-panel cm-panel">
    <div className="panel-head">
      <div><h3>{title}</h3><p>{subtitle}</p></div>
      {!jobId && <select value={jobFilter} onChange={e => setJobFilter(e.target.value)}>
        <option value="active">ทุกใบงาน (ไม่รวมที่ยกเลิก)</option>
        <option value="all">ทุกใบงาน (รวมที่ยกเลิก)</option>
        {jobs.map(j => <option key={j.id} value={j.id}>{j.job_no || 'WO'} · {j.title}</option>)}
      </select>}
    </div>
    {s.total === 0 ? <Empty text="ยังไม่มีอุปกรณ์ในใบงานให้ตรวจสอบ" /> : <>
      <div className="cm-summary">
        <div className="cm-ring" style={{ '--p': s.pct }}><b>{s.pct}%</b><small>ครบถ้วน</small></div>
        <div className="cm-bars">
          <div className="cm-bar"><span>อุปกรณ์ที่ข้อมูลครบทั้งก่อน–หลัง</span><div><i style={{ width: s.pct + '%' }} /></div><b>{s.complete}/{s.total}</b></div>
          <div className="cm-bar"><span>มีรูปก่อนปฏิบัติงาน</span><div><i className="b" style={{ width: Math.round(photoBefore / s.total * 100) + '%' }} /></div><b>{photoBefore}/{s.total}</b></div>
          <div className="cm-bar"><span>มีรูปหลังปฏิบัติงาน</span><div><i className="a" style={{ width: Math.round(photoAfter / s.total * 100) + '%' }} /></div><b>{photoAfter}/{s.total}</b></div>
        </div>
        <div className="cm-chips">
          {[['all', `ทั้งหมด ${s.total}`], ['incomplete', `ไม่ครบ ${s.incomplete}`], ['complete', `ครบ ${s.complete}`]].map(([id, l]) => <button key={id} className={show === id ? 'on' : ''} onClick={() => setShow(id)}>{l}</button>)}
        </div>
      </div>
      {s.incomplete > 0 && <div className="cm-alert"><AlertTriangle size={16} /> พบอุปกรณ์ข้อมูลไม่ครบ {s.incomplete} รายการ — ควรบันทึกผลตรวจและแนบรูปให้ครบก่อนปิดงานหรือออกรายงาน</div>}
      <div className="table-wrap">
        <table className="cm-table">
          <thead><tr><th>อุปกรณ์</th>{!jobId && <th>ใบงาน</th>}<th>ก่อนปฏิบัติงาน<small> (ผลตรวจ · รูป)</small></th><th>หลังปฏิบัติงาน<small> (ผลตรวจ · รูป)</small></th><th>สถานะ</th></tr></thead>
          <tbody>{list.map(r => <tr key={r.key} className={r.complete ? '' : 'cm-bad'}>
            <td><b className="code">{r.asset.asset_code}</b><small className="sub">{r.asset.name}</small></td>
            {!jobId && <td><button className="open-btn" onClick={() => onOpenJob?.(r.job.id)}>{r.job.job_no || 'WO'}</button><small className="sub">{r.job.title} · {fmt(r.job.work_date)}</small></td>}
            <td><Cell ins={r.beforeIns} photos={r.beforePhotos} /></td>
            <td><Cell ins={r.afterIns} photos={r.afterPhotos} /></td>
            <td>{r.complete ? <span className="status done">ครบถ้วน</span> : <span className="status pending">ขาด: {r.missing.join(', ')}</span>}</td>
          </tr>)}</tbody>
        </table>
        {!list.length && <Empty text="ไม่มีรายการในตัวกรองนี้" />}
      </div>
    </>}
  </section>;
}
