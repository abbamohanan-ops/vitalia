const SUPABASE_URL="https://mopafghifqnnufstgagz.supabase.co";
const $=id=>document.getElementById(id);
let sb=null, loading=false, authListener=null;
function status(text,kind=""){const el=$("status");el.textContent=text;el.className="status"+(kind?" "+kind:"");}
function init(){
 const key=$("key").value.trim()||localStorage.getItem("vitalia-publishable-key");
 if(!key)return null;
 localStorage.setItem("vitalia-publishable-key",key);
 if(sb)return sb;
 sb=window.supabase.createClient(SUPABASE_URL,key,{auth:{persistSession:true,autoRefreshToken:true,detectSessionInUrl:true}});
 authListener=sb.auth.onAuthStateChange((event,session)=>{
  if(session&&(event==="SIGNED_IN"||event==="INITIAL_SESSION"||event==="TOKEN_REFRESHED")){
   status("Verified and signed in. Loading your latest WHOOP readings…","good");
   setTimeout(()=>loadDashboard(),0);
  }else if(event==="INITIAL_SESSION"&&!session){
   status("Not signed in yet. Enter your email and request a secure link.");
  }
 });
 return sb;
}
async function processEmailLink(){
 const url=new URL(location.href), tokenHash=url.searchParams.get("token_hash"), type=url.searchParams.get("type"), code=url.searchParams.get("code");
 const hashParams=new URLSearchParams(location.hash.slice(1));
 const authError=url.searchParams.get("error_description")||hashParams.get("error_description");
 if(authError){status("Email verification failed: "+authError.replace(/\+/g," "),"bad");return;}
 if(tokenHash){
  status("Confirming your email address securely…");
  const validType=["email","signup","magiclink","recovery","invite","email_change"].includes(type)?type:"email";
  const {data,error}=await sb.auth.verifyOtp({token_hash:tokenHash,type:validType});
  if(error){status("We couldn't verify this link: "+error.message+". Request a new sign-in email and use the newest link.","bad");return;}
  history.replaceState({},document.title,location.pathname);
  status("Email verified successfully. You are signed in. Loading WHOOP data…","good");
  if(data.session)await loadDashboard();
  return;
 }
 if(code){
  status("Completing secure sign-in…");
  const {data,error}=await sb.auth.exchangeCodeForSession(code);
  if(error){status("The sign-in link could not be completed: "+error.message+". Request a fresh link.","bad");return;}
  history.replaceState({},document.title,location.pathname);
  status("Email verified and sign-in complete. Loading WHOOP data…","good");
  if(data.session)await loadDashboard();
  return;
 }
 const {data:{session},error}=await sb.auth.getSession();
 if(error)throw error;
 if(session)await loadDashboard();
 else status("Connect your account using the email address authorised for Vitalia.");
}
function metric(label,value,unit,indicator="Data recorded",tone="neutral",hint="",progress=null){
 const card=document.createElement("article");card.className="metric";
 const top=document.createElement("div");top.className="metric-top";
 const l=document.createElement("div");l.className="label";l.textContent=label;
 const pill=document.createElement("span");pill.className="pill "+tone;pill.textContent=indicator;
 top.append(l,pill);
 const row=document.createElement("div");row.className="value-row";
 const v=document.createElement("div");v.className="value";v.textContent=value===null||value===undefined?"—":String(value);
 const u=document.createElement("span");u.className="unit";u.textContent=unit||"";
 row.append(v,u);card.append(top,row);
 if(hint){const h=document.createElement("div");h.className="hint";h.textContent=hint;card.append(h);}
 if(progress!==null&&Number.isFinite(Number(progress))){const meter=document.createElement("div");meter.className="meter "+tone;const fill=document.createElement("span");fill.style.width=Math.max(0,Math.min(100,Number(progress)))+"%";meter.append(fill);card.append(meter);}
 return card;
}
async function loadDashboard(){
 if(loading||!sb)return;
 loading=true;
 try{
  const {data:{session},error:sessionError}=await sb.auth.getSession();
  if(sessionError)throw sessionError;
  if(!session){$("dashboard").classList.add("hidden");status("You are not signed in. Request a fresh secure email link to continue.");return;}
  status("Signed in. Loading your protected WHOOP summary…","good");
  const {data,error}=await sb.functions.invoke("whoop-dashboard");
  if(error){
   let detail="";
   try{
    const response=error.context;
    if(response&&typeof response.clone==="function"){
     const body=await response.clone().json();
     detail=body?.error||body?.message||"";
    }
   }catch(_){}
   throw Error(detail||error.message||"The WHOOP dashboard function failed. Check its Supabase logs.");
  }
  if(!data?.success)throw Error(data?.error||"Could not load WHOOP data.");
  const r=data.latest?.recovery||{},s=data.latest?.sleep||{},c=data.latest?.cycle||{};
  const root=$("metrics");root.replaceChildren(
   metric("RECOVERY",r.recovery,"%"),
   metric("HEART RATE VARIABILITY",r.hrv,"ms"),
   metric("RESTING HEART RATE",r.rhr,"bpm"),
   metric("SLEEP PERFORMANCE",s.performance,"%"),
   metric("SLEEP DURATION",s.durationHours,"hours"),
   metric("DAILY STRAIN",c.strain,"WHOOP strain")
  );
  $("sync-time").textContent="Last sync: "+(data.syncedAt?new Date(data.syncedAt).toLocaleString():"not reported")+" · "+(data.counts?.recovery||0)+" recovery records · "+(data.counts?.sleep||0)+" sleep records";
  const hrvValue=Number(r.hrv);
  $("hrv-reading-summary").textContent=Number.isFinite(hrvValue)?`Your latest recorded HRV is ${hrvValue.toFixed(1)} ms. This is the beat-to-beat timing variation WHOOP measured during sleep. By itself,  ${hrvValue.toFixed(1)} ms cannot be labelled good, bad, high or low for you: the useful question is whether it is above, near or below your own recent baseline.`:"No HRV reading was returned in the latest sync. When a value is available, Vitalia will explain it against your personal trend.";
  $("dashboard").classList.remove("hidden");
  status("Your WHOOP dashboard is connected and up to date.","good");
 }catch(e){status(e.message||"Could not load your WHOOP dashboard.","bad");}
 finally{loading=false;}
}
$("send").addEventListener("click",async()=>{
 const button=$("send");
 try{
  init();
  const email=$("email").value.trim();
  if(!email)throw Error("Please enter your email address.");
  button.disabled=true;status("Sending your secure sign-in email…");
  const {error}=await sb.auth.signInWithOtp({email,options:{emailRedirectTo:location.origin+location.pathname}});
  if(error)throw error;
  status("Email sent. Open the newest message and select “Confirm email address”. You’ll return here and see a verification result.","good");
 }catch(e){status(e.message||"Could not send the sign-in email.","bad");}
 finally{button.disabled=false;}
});
$("refresh").addEventListener("click",async()=>{try{if(!init())throw Error("Enter your Supabase publishable key first.");await processEmailLink();}catch(e){status(e.message||"Refresh failed.","bad");}});
const savedKey=localStorage.getItem("vitalia-publishable-key");
if(savedKey)$("key").value=savedKey;
(async()=>{try{if(!init()){status("Enter your Supabase publishable key, then select Refresh. Your email confirmation will be completed here.");return;}await processEmailLink();}catch(e){status(e.message||"Unable to initialise secure sign-in.","bad");}})();
