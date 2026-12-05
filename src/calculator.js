export const mins=t=>t?Number(t.slice(0,2))*60+Number(t.slice(3,5)):0;
export const duration=(a,b)=>a&&b?Math.max(0,mins(b)-mins(a)):0;
export const fmt=n=>`${Math.floor(n/60)}h ${Math.round(n%60)}m`;
export const money=n=>Number(n||0).toLocaleString('en-IN',{style:'currency',currency:'INR'});
export const late=a=>a.status==='present'&&a.check_in?Math.max(0,mins(a.check_in)-mins(a.shift_start)):0;
export const hourly=(e,p)=>Number(p?.monthly_salary||0)/Number(e?.working_days||26)/Number(e?.paid_hours||8)*Number(p?.multiplier??1);
export const today=()=>new Intl.DateTimeFormat('en-CA',{timeZone:'Asia/Kolkata',year:'numeric',month:'2-digit',day:'2-digit'}).format(new Date());
export function monthBounds(m){const [y,n]=m.split('-').map(Number);return [m+'-01',`${n===12?y+1:y}-${String(n===12?1:n+1).padStart(2,'0')}-01`]}
export function validDate(s){return /^\d{4}-\d{2}-\d{2}$/.test(s)&&!isNaN(Date.parse(s))&&new Date(s+'T00:00:00Z').toISOString().slice(0,10)===s}
export function validTime(s){return /^([01]\d|2[0-3]):[0-5]\d$/.test(s)}
