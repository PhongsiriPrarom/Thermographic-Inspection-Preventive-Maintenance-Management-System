// Vercel Cron (สำรอง): เรียกทุกวันตาม vercel.json เพื่อปลุก Supabase
export default async function handler(req, res) {
  const url = (process.env.VITE_SUPABASE_URL || '').trim();
  const key = (process.env.VITE_SUPABASE_PUBLISHABLE_KEY || process.env.VITE_SUPABASE_ANON_KEY || '').trim();
  if (!url || !key) return res.status(500).json({ ok: false, error: 'missing Supabase env' });
  try {
    const r = await fetch(`${url}/rest/v1/rpc/keepalive`, {
      method: 'POST',
      headers: { apikey: key, Authorization: `Bearer ${key}`, 'Content-Type': 'application/json' },
      body: '{}',
    });
    res.status(r.ok ? 200 : 502).json({ ok: r.ok, status: r.status, at: new Date().toISOString() });
  } catch (e) {
    res.status(502).json({ ok: false, error: String(e.message || e) });
  }
}
