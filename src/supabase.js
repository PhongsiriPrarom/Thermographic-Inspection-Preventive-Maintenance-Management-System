import { createClient } from '@supabase/supabase-js';

// Vite exposes only variables prefixed with VITE_ to the browser.
// Supabase accepts both the newer publishable key and the legacy anon key.
const url = (import.meta.env.VITE_SUPABASE_URL || '').trim();
const key = (
  import.meta.env.VITE_SUPABASE_PUBLISHABLE_KEY ||
  import.meta.env.VITE_SUPABASE_ANON_KEY ||
  ''
).trim();

const isValidUrl = /^https:\/\/[a-z0-9-]+\.supabase\.co$/i.test(url);
export const isConfigured = Boolean(isValidUrl && key && !key.includes('YOUR_'));

export const supabase = isConfigured
  ? createClient(url, key, {
      auth: {
        persistSession: true,
        autoRefreshToken: true,
        detectSessionInUrl: true,
      },
    })
  : null;
