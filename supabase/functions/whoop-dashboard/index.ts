import { createClient } from "https://esm.sh/@supabase/supabase-js@2";
const cors = {"Access-Control-Allow-Origin":"https://abbamohanan-ops.github.io","Access-Control-Allow-Headers":"authorization, x-client-info, apikey, content-type","Access-Control-Allow-Methods":"GET, POST, OPTIONS"};
const json = (body: unknown, status=200) => new Response(JSON.stringify(body), {status, headers:{...cors,"content-type":"application/json","cache-control":"no-store"}});
const n = (...values: unknown[]) => { for (const v of values) if (typeof v === "number" && Number.isFinite(v)) return v; return null; };
const dateOf = (r:any) => r.started_at ?? r.payload?.start ?? r.payload?.created_at ?? r.fetched_at;
const iso = (r:any) => { const d=new Date(dateOf(r)); return Number.isNaN(d.getTime())?null:d.toISOString(); };
const hours = (milliseconds: unknown) => typeof milliseconds === "number" && Number.isFinite(milliseconds) ? Math.round(milliseconds / 3600000 * 10) / 10 : null;
Deno.serve(async (req) => {
 if (req.method === "OPTIONS") return new Response("ok",{headers:cors});
 const auth=req.headers.get("Authorization"), url=Deno.env.get("SUPABASE_URL"), service=Deno.env.get("SUPABASE_SERVICE_ROLE_KEY"), anon=Deno.env.get("SUPABASE_ANON_KEY"), owner=Deno.env.get("WHOOP_OWNER_EMAIL")?.trim().toLowerCase();
 if (!auth?.startsWith("Bearer ")) return json({error:"Sign in to Vitalia first."},401);
 if (!url||!service||!anon||!owner) return json({error:"Set WHOOP_OWNER_EMAIL in Supabase secrets before using this dashboard."},500);
 const authClient=createClient(url,anon,{auth:{persistSession:false},global:{headers:{Authorization:auth}}});
 const {data:u,error:ue}=await authClient.auth.getUser();
 if (ue||!u.user?.email) return json({error:"Your sign-in session is invalid. Please sign in again."},401);
 if (u.user.email.trim().toLowerCase()!==owner) return json({error:"This account is not authorised to view WHOOP data."},403);
 const db=createClient(url,service,{auth:{persistSession:false}});
 const {data,error}=await db.from("whoop_data").select("data_type,record_id,started_at,payload,fetched_at").order("started_at",{ascending:false}).limit(250);
 if(error){console.error("WHOOP dashboard query failed",error.code,error.message);return json({error:"Could not load WHOOP dashboard data."},500);}
 const rows=data??[], by=(t:string)=>rows.filter((r:any)=>r.data_type===t).sort((a:any,b:any)=>new Date(dateOf(b)).getTime()-new Date(dateOf(a)).getTime());
 const recovery=by("recovery").map((r:any)=>({date:iso(r),recovery:n(r.payload?.score?.recovery_score,r.payload?.recovery_score),hrv:n(r.payload?.score?.hrv_rmssd_milli,r.payload?.hrv_rmssd_milli),rhr:n(r.payload?.score?.resting_heart_rate,r.payload?.resting_heart_rate),spo2:n(r.payload?.score?.spo2_percentage,r.payload?.spo2_percentage),skinTemp:n(r.payload?.score?.skin_temp_celsius,r.payload?.skin_temp_celsius),respiratoryRate:n(r.payload?.score?.respiratory_rate,r.payload?.respiratory_rate)}));
 const sleep=by("sleep").map((r:any)=>{const s=r.payload?.score??{},st=s.stage_summary??{};const asleep=n(s.total_sleep_time_milli,typeof st.total_light_sleep_time_milli==="number"&&typeof st.total_slow_wave_sleep_time_milli==="number"&&typeof st.total_rem_sleep_time_milli==="number"?st.total_light_sleep_time_milli+st.total_slow_wave_sleep_time_milli+st.total_rem_sleep_time_milli:null);return {date:iso(r),performance:n(s.sleep_performance_percentage,s.sleep_performance),durationHours:hours(asleep),efficiency:n(s.sleep_efficiency_percentage),consistency:n(s.sleep_consistency_percentage),respiratoryRate:n(s.respiratory_rate),disturbances:n(st.disturbance_count),awakeHours:hours(st.total_awake_time_milli),lightHours:hours(st.total_light_sleep_time_milli),deepHours:hours(st.total_slow_wave_sleep_time_milli),remHours:hours(st.total_rem_sleep_time_milli)};});
 const cycles=by("cycle").map((r:any)=>({date:iso(r),strain:n(r.payload?.score?.strain,r.payload?.strain),averageHeartRate:n(r.payload?.score?.average_heart_rate,r.payload?.average_heart_rate),maxHeartRate:n(r.payload?.score?.max_heart_rate,r.payload?.max_heart_rate)}));
 const workouts=by("workout").slice(0,20).map((r:any)=>({date:iso(r),sport:r.payload?.sport_name??"Workout",strain:n(r.payload?.score?.strain,r.payload?.strain),durationMinutes:typeof r.payload?.end==="string"&&typeof r.payload?.start==="string"?Math.max(0,Math.round((new Date(r.payload.end).getTime()-new Date(r.payload.start).getTime())/60000)):null,averageHeartRate:n(r.payload?.score?.average_heart_rate,r.payload?.average_heart_rate),maxHeartRate:n(r.payload?.score?.max_heart_rate,r.payload?.max_heart_rate)}));
 const conn=await db.from("whoop_connections").select("last_synced_at").eq("id",1).maybeSingle();
 return json({success:true,syncedAt:conn.data?.last_synced_at??rows[0]?.fetched_at??null,counts:{recovery:recovery.length,sleep:sleep.length,cycles:cycles.length,workouts:workouts.length},latest:{recovery:recovery[0]??null,sleep:sleep[0]??null,cycle:cycles[0]??null},trends:{recovery:recovery.slice(0,30).reverse(),sleep:sleep.slice(0,30).reverse(),cycles:cycles.slice(0,30).reverse()},workouts});
});
