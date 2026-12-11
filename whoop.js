const SUPABASE_URL="https://mopafghifqnnufstgagz.supabase.co";
const $=id=>document.getElementById(id);
let sb=null, loading=false;
function message(text){$("status").textContent=text;}
function init(){
 const key=$("key").value.trim()||localStorage.getItem("vitalia-publishable-key");
 if(!key)throw Error("Enter the Supabase publishable key.");
 localStorage.setItem("vitalia-publishable-key",key);
 if(sb)return;
 sb=window.supabase.createClient(SUPABASE_URL,key,{auth:{persistSession:true,autoRefreshToken:true,detectSessionInUrl:true}});
 sb.auth.onAuthStateChange((event,session)=>{
  if(session&&(event==="SIGNED_IN"||event==="INITIAL_SESSION"||event==="TOKEN_REFRESHED")){
   message("Email verified. Signing you in and loading your WHOOP data…");
   setTimeout(()=>loadDashboard(),0);
  }else if(event==="INITIAL_SESSION"&&!session){
   message("Enter your email and send a sign-in link. After confirming, this page will detect your session.");
  }
 });
}
async function loadDashboard(){
 if(loading||!sb)return;
 loading=true;
 try{
  const {data:{session},error:sessionError}=await sb.auth.getSession();
  if(sessionError)throw sessionError;
  if(!session){message("Your email link was opened, but no active session was found. Please request a fresh sign-in link from this page.");return;}
  message("Signed in. Loading your protected WHOOP summary…");
  const {data,error}=await sb.functions.invoke("whoop-dashboard");
  if(error)throw error;
  if(!data?.success)throw Error(data?.error||"Could not load WHOOP data.");
  const r=data.latest?.recovery||{},s=data.latest?.sleep||{},c=data.latest?.cycle||{};
  $("metrics").innerHTML="<h2>Recovery: "+(r.recovery??"—")+"%</h2><h2>HRV: "+(r.hrv??"—")+" ms</h2><h2>Resting heart rate: "+(r.rhr??"—")+" bpm</h2><h2>Sleep performance: "+(s.performance??"—")+"%</h2><h2>Sleep duration: "+(s.durationHours??"—")+" hours</h2><h2>Strain: "+(c.strain??"—")+"</h2><p>Records: "+data.counts.recovery+" recovery · "+data.counts.sleep+" sleep · "+data.counts.cycles+" cycles</p>";
  message("WHOOP dashboard updated. Last sync: "+(data.syncedAt||"not reported"));
 }catch(e){message(e.message||"Could not load your WHOOP dashboard.");}
 finally{loading=false;}
}
$("send").onclick=async()=>{
 try{
  init();
  const email=$("email").value.trim();
  if(!email)throw Error("Enter your email address.");
  message("Sending a secure sign-in email…");
  const {error}=await sb.auth.signInWithOtp({email,options:{emailRedirectTo:location.origin+location.pathname}});
  if(error)throw error;
  message("Email sent. Open the confirmation link in this same browser. This page will automatically detect your sign-in.");
 }catch(e){message(e.message||"Could not send the sign-in email.");}
};
$("refresh").onclick=async()=>{try{init();await loadDashboard();}catch(e){message(e.message||"Refresh failed.");}};
const savedKey=localStorage.getItem("vitalia-publishable-key");
if(savedKey){$("key").value=savedKey;try{init();}catch(e){message(e.message);}}
