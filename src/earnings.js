import {mins} from './calculator.js';
const sum=(xs,f)=>xs.reduce((n,x)=>n+f(x),0);
const union=intervals=>{const out=[];for(const [a,b] of intervals.filter(([a,b])=>b>a).sort((a,b)=>a[0]-b[0])){const last=out.at(-1);if(last&&a<=last[1])last[1]=Math.max(last[1],b);else out.push([a,b]);}return sum(out,([a,b])=>b-a);};
const interval=r=>[mins(r.start_time),mins(r.end_time)];
const cents=n=>Math.round(Number(n)*100);
const currency=n=>n/100;
/** Current-rate accrual estimate, not a payroll ledger. One full base day per completed present record.
 * An open check-in projects one pending day; approved days take priority under the monthly cap.
 * Leave, absences, and missing dates accrue zero; only recorded deductions are subtracted.
 * OT intervals are merged per date; pending minutes exclude already-approved intervals.
 */
export function earnings(e,p,attendance=[],overtime=[],deductions=[],month='',asOf='9999-12-31'){
  if(!e||!p||p.monthly_salary==null)return null;
  const base=cents(p.monthly_salary),days=Number(e.working_days),hours=Number(e.paid_hours),multiplier=Number(p.multiplier);
  if(!Number.isSafeInteger(base)||base<0||!Number.isInteger(days)||days<1||!Number.isFinite(hours)||hours<=0||!Number.isFinite(multiplier)||multiplier<0)return null;
  const within=r=>r.employee_id===e.id&&r.work_date.startsWith(month+'-')&&r.work_date<=asOf;
  const a=attendance.filter(within),o=overtime.filter(within),d=deductions.filter(within);
  const map=new Map(),row=date=>{if(!map.has(date))map.set(date,{date,attendance:null,approvedBase:0,pendingBase:0,approvedOT:0,pendingOT:0,approvedMinutes:0,pendingMinutes:0,deductions:0,capped:false});return map.get(date);};
  for(const r of a)row(r.work_date).attendance=r;
  const present=a.filter(r=>r.status==='present'&&r.check_in&&['approved','pending'].includes(r.review)&&(r.review==='pending'||r.check_out));
  const ordered=[...present].sort((x,y)=>Number(y.review==='approved')-Number(x.review==='approved')||x.work_date.localeCompare(y.work_date));
  let credited=0;
  for(const r of ordered){const v=row(r.work_date);if(credited>=days){v.capped=true;continue;}const amount=Math.round(base*(credited+1)/days)-Math.round(base*credited/days);credited++;v[r.review==='approved'?'approvedBase':'pendingBase']=amount;}
  const hourly=base/days/hours*multiplier;
  for(const date of new Set(o.map(r=>r.work_date))){const v=row(date),entries=o.filter(r=>r.work_date===date),approved=entries.filter(r=>r.review==='approved').map(interval),pending=entries.filter(r=>r.review==='pending').map(interval);v.approvedMinutes=union(approved);v.pendingMinutes=union([...approved,...pending])-v.approvedMinutes;v.approvedOT=Math.round(v.approvedMinutes*hourly/60);v.pendingOT=Math.round((v.approvedMinutes+v.pendingMinutes)*hourly/60)-v.approvedOT;}
  for(const r of d)row(r.work_date).deductions+=cents(r.amount);
  const raw=[...map.values()].sort((a,b)=>b.date.localeCompare(a.date));
  const approvedBase=sum(raw,r=>r.approvedBase),pendingBase=sum(raw,r=>r.pendingBase),approvedOT=sum(raw,r=>r.approvedOT),pendingOT=sum(raw,r=>r.pendingOT),ded=sum(raw,r=>r.deductions);
  return {monthlySalary:currency(base),dailyRate:base/days/100,hourlyRate:hourly/100,days,credited,approvedDays:Math.min(days,present.filter(r=>r.review==='approved').length),pendingDays:Math.max(0,credited-Math.min(days,present.filter(r=>r.review==='approved').length)),approvedBase:currency(approvedBase),pendingBase:currency(pendingBase),approvedOT:currency(approvedOT),pendingOT:currency(pendingOT),approvedMinutes:sum(raw,r=>r.approvedMinutes),pendingMinutes:sum(raw,r=>r.pendingMinutes),deductions:currency(ded),approvedNet:currency(approvedBase+approvedOT-ded),pendingTotal:currency(pendingBase+pendingOT),estimatedNet:currency(approvedBase+pendingBase+approvedOT+pendingOT-ded),rows:raw.map(r=>({...r,...Object.fromEntries(['approvedBase','pendingBase','approvedOT','pendingOT','deductions'].map(k=>[k,currency(r[k])])),net:currency(r.approvedBase+r.pendingBase+r.approvedOT+r.pendingOT-r.deductions)}))};
}
