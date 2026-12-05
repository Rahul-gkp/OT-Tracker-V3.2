import { createClient } from '@supabase/supabase-js';
const raw=import.meta.env.VITE_SUPABASE_URL?.trim();
const key=import.meta.env.VITE_SUPABASE_PUBLISHABLE_KEY?.trim();
let url='';try{const u=new URL(raw);if(u.protocol==='https:'&&!u.username&&!u.password&&(!u.pathname.replace(/\/$/,'')||u.pathname.replace(/\/$/,'')==='/rest/v1'))url=u.origin;}catch{}
export const supabase=url&&key?.startsWith('sb_publishable_')?createClient(url,key):null;
