import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": "https://abbamohanan-ops.github.io",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors, "content-type": "application/json", "cache-control": "no-store" } });

async function refreshWhoopToken(row: any, supabase: any) {
  const clientId = Deno.env.get("WHOOP_CLIENT_ID")!;
  const clientSecret = Deno.env.get("WHOOP_CLIENT_SECRET")!;
  const tokenResponse = await fetch("https://api.prod.whoop.com/oauth/oauth2/token", {
    method: "POST",
    headers: { "content-type": "application/x-www-form-urlencoded", "accept": "application/json" },
    body: new URLSearchParams({
      grant_type: "refresh_token",
      refresh_token: row.refresh_token,
      client_id: clientId,
      client_secret: clientSecret,
    }),
  });
  const token = await tokenResponse.json().catch(() => ({}));
  if (!tokenResponse.ok || !token.access_token) {
    console.error("WHOOP refresh failed", tokenResponse.status, JSON.stringify(token));
    throw new Error("WHOOP token refresh failed. Please reconnect WHOOP from Vitalia.");
  }
  const expiresAt = new Date(Date.now() + Number(token.expires_in ?? 3600) * 1000).toISOString();
  const updated = {
    access_token: token.access_token,
    refresh_token: token.refresh_token ?? row.refresh_token,
    token_type: token.token_type ?? "Bearer",
    scope: token.scope ?? row.scope,
    expires_at: expiresAt,
    updated_at: new Date().toISOString(),
  };
  const { error } = await supabase.from("whoop_connections").update(updated).eq("id", 1);
  if (error) throw new Error("Could not save refreshed WHOOP credentials.");
  return { ...row, ...updated };
}

async function fetchCollection(accessToken: string, path: string, start: string, end: string) {
  const all: any[] = [];
  let nextToken: string | null = null;
  for (let page = 0; page < 10; page++) {
    const url = new URL("https://api.prod.whoop.com/developer/v2" + path);
    url.searchParams.set("limit", "25");
    url.searchParams.set("start", start);
    url.searchParams.set("end", end);
    if (nextToken) url.searchParams.set("nextToken", nextToken);
    const response = await fetch(url, { headers: { authorization: "Bearer " + accessToken, accept: "application/json" } });
    const payload = await response.json().catch(() => ({}));
    if (!response.ok) {
      console.error("WHOOP API request failed", path, response.status, JSON.stringify(payload));
      throw new Error("WHOOP data request failed for " + path + " (HTTP " + response.status + ").");
    }
    all.push(...(payload.records ?? []));
    nextToken = payload.next_token ?? null;
    if (!nextToken) break;
  }
  return all;
}

function recordStart(record: any) {
  return record.start ?? record.created_at ?? null;
}

async function stableWorkoutUuid(workoutId: string) {
  const digest = await crypto.subtle.digest("SHA-256", new TextEncoder().encode("vitalia-whoop-workout:" + workoutId));
  const bytes = new Uint8Array(digest).slice(0, 16);
  bytes[6] = (bytes[6] & 0x0f) | 0x50;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  const hex = Array.from(bytes).map((b) => b.toString(16).padStart(2, "0")).join("");
  return `${hex.slice(0,8)}-${hex.slice(8,12)}-${hex.slice(12,16)}-${hex.slice(16,20)}-${hex.slice(20)}`;
}

function finiteNumber(value: unknown): number | null {
  return typeof value === "number" && Number.isFinite(value) ? value : null;
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json({ error: "Use POST to sync WHOOP data." }, 405);

  const authorization = req.headers.get("Authorization");
  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  const owner = Deno.env.get("WHOOP_OWNER_EMAIL")?.trim().toLowerCase();
  if (!authorization?.startsWith("Bearer ") || !supabaseUrl || !anonKey || !serviceKey || !owner) {
    return json({ error: "Sign in to Vitalia first. WHOOP sync is not configured." }, 401);
  }
  const authClient = createClient(supabaseUrl, anonKey, {
    auth: { persistSession: false },
    global: { headers: { Authorization: authorization } },
  });
  const { data: authData, error: authError } = await authClient.auth.getUser();
  if (authError || !authData.user?.email || authData.user.email.trim().toLowerCase() !== owner) {
    return json({ error: "This account is not authorised to sync WHOOP data." }, 403);
  }
  const supabase = createClient(supabaseUrl, serviceKey, { auth: { persistSession: false } });
  const { data: connection, error: connectionError } = await supabase
    .from("whoop_connections").select("*").eq("id", 1).maybeSingle();
  if (connectionError || !connection) return json({ error: "No WHOOP account is connected. Connect WHOOP first." }, 404);

  try {
    let current = connection;
    if (!current.access_token || !current.expires_at || new Date(current.expires_at).getTime() < Date.now() + 120000) {
      if (!current.refresh_token) return json({ error: "No refresh token is stored. Reconnect WHOOP." }, 409);
      current = await refreshWhoopToken(current, supabase);
    }

    const end = new Date();
    const start = new Date(end.getTime() - 30 * 24 * 60 * 60 * 1000);
    const startIso = start.toISOString(), endIso = end.toISOString();

    const [cycles, recoveries, sleeps, workouts] = await Promise.all([
      fetchCollection(current.access_token, "/cycle", startIso, endIso),
      fetchCollection(current.access_token, "/recovery", startIso, endIso),
      fetchCollection(current.access_token, "/activity/sleep", startIso, endIso),
      fetchCollection(current.access_token, "/activity/workout", startIso, endIso),
    ]);

    const profileResponse = await fetch("https://api.prod.whoop.com/developer/v2/user/profile/basic", {
      headers: { authorization: "Bearer " + current.access_token, accept: "application/json" },
    });
    const profile = profileResponse.ok ? await profileResponse.json() : null;
    const bodyResponse = await fetch("https://api.prod.whoop.com/developer/v2/user/measurement/body", {
      headers: { authorization: "Bearer " + current.access_token, accept: "application/json" },
    });
    const body = bodyResponse.ok ? await bodyResponse.json() : null;

    const batches = [
      ["cycle", cycles],
      ["recovery", recoveries],
      ["sleep", sleeps],
      ["workout", workouts],
      ...(profile ? [["profile", [profile]] as [string, any[]]] : []),
      ...(body ? [["body_measurement", [body]] as [string, any[]]] : []),
    ];
    let saved = 0;
    for (const [type, records] of batches as [string, any[]][]) {
      const rowsById = new Map<string, any>();
      for (const record of records) {
        const naturalId = record.id ?? record.cycle_id ?? record.sleep_id ?? record.workout_id;
        let recordId: string;
        if (naturalId !== undefined && naturalId !== null) {
          recordId = String(naturalId);
        } else {
          const stableValue = JSON.stringify(record);
          const digest = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(type + ":" + stableValue));
          recordId = Array.from(new Uint8Array(digest)).map((byte) => byte.toString(16).padStart(2, "0")).join("");
        }
        rowsById.set(recordId, {
          data_type: type,
          record_id: recordId,
          started_at: recordStart(record),
          payload: record,
          fetched_at: new Date().toISOString(),
        });
      }
      const rows = Array.from(rowsById.values());
      for (let i = 0; i < rows.length; i += 100) {
        const { error } = await supabase.from("whoop_data").upsert(rows.slice(i, i + 100), { onConflict: "data_type,record_id" });
        if (error) {
          console.error("WHOOP database upsert failed", { data_type: type, code: error.code, message: error.message, details: error.details, hint: error.hint });
          throw new Error("Could not save WHOOP " + type + " data (database error " + (error.code ?? "unknown") + "). Check whoop-sync logs.");
        }
        saved += rows.slice(i, i + 100).length;
      }
    }
    // Mirror WHOOP workouts into the owner's unified health journal. The deterministic
    // UUID derived from the WHOOP workout ID makes every refresh idempotent.
    // Workout mirroring is best-effort: it must never prevent the core WHOOP
    // dashboard data from syncing. Keep detailed database diagnostics in server logs.
    let importedWorkouts = 0;
    let workoutImportWarning: string | null = null;
    try {
      const { data: healthProfile, error: healthProfileError } = await supabase
        .from("health_profiles")
        .select("id")
        .eq("owner_user_id", authData.user.id)
        .maybeSingle();

      if (healthProfileError) {
        console.error("WHOOP health profile lookup failed", {
          code: healthProfileError.code, message: healthProfileError.message,
          details: healthProfileError.details, hint: healthProfileError.hint,
        });
        workoutImportWarning = `Profile lookup failed (${healthProfileError.code ?? "unknown"}): ${healthProfileError.message}`;
      } else if (!healthProfile?.id) {
        workoutImportWarning = "No private health profile exists for this signed-in owner.";
      } else {
        // Re-read the exact persisted WHOOP workout payloads. This keeps the
        // journal import tied to the same source records shown in the WHOOP tab.
        const { data: storedWorkouts, error: storedWorkoutsError } = await supabase
          .from("whoop_data")
          .select("record_id,payload")
          .eq("data_type", "workout")
          .order("started_at", { ascending: false })
          .limit(100);
        if (storedWorkoutsError) {
          console.error("WHOOP persisted workout lookup failed", storedWorkoutsError);
          workoutImportWarning = `Could not read saved WHOOP workouts (${storedWorkoutsError.code ?? "unknown"}): ${storedWorkoutsError.message}`;
        } else {
          const exerciseRows = [];
          let skipped = 0;
          for (const stored of (storedWorkouts ?? [])) {
            const workout = stored.payload ?? {};
            const whoopId = stored.record_id ?? workout.id ?? workout.workout_id;
            const startAt = workout.start ?? workout.created_at ?? null;
            if (!whoopId || !startAt || Number.isNaN(new Date(startAt).getTime())) {
              skipped++;
              console.warn("Skipping WHOOP workout with missing ID or valid start", {
                recordId: stored.record_id, hasStart: !!startAt,
              });
              continue;
            }
            const score = workout.score ?? {};
            const endAt = workout.end ?? null;
            const durationMinutes = endAt && !Number.isNaN(new Date(endAt).getTime())
              ? Math.max(0, Math.round((new Date(endAt).getTime() - new Date(startAt).getTime()) / 60000))
              : null;
            const sport = workout.sport_name ?? "Workout";
            const averageHeartRate = finiteNumber(score.average_heart_rate ?? workout.average_heart_rate);
            const maxHeartRate = finiteNumber(score.max_heart_rate ?? workout.max_heart_rate);
            const strain = finiteNumber(score.strain ?? workout.strain);
            const kilojoules = finiteNumber(score.kilojoule ?? score.kilojoules ?? workout.kilojoule);
            const caloriesKcal = kilojoules === null ? null : Math.round(kilojoules / 4.184);
            const distanceMeters = finiteNumber(score.distance_meter ?? workout.distance_meter);
            const distanceKm = distanceMeters === null ? null : distanceMeters / 1000;
            const percentRecorded = finiteNumber(score.percent_recorded ?? workout.percent_recorded);
            const noteParts = ["Imported from WHOOP"];
            if (averageHeartRate !== null) noteParts.push(`average HR ${Math.round(averageHeartRate)} bpm`);
            if (maxHeartRate !== null) noteParts.push(`max HR ${Math.round(maxHeartRate)} bpm`);
            if (caloriesKcal !== null) noteParts.push(`about ${caloriesKcal} kcal`);
            if (strain !== null) noteParts.push(`strain ${strain.toFixed(1)}`);
            if (percentRecorded !== null) noteParts.push(`${Math.round(percentRecorded)}% recorded`);
            exerciseRows.push({
              profile_id: healthProfile.id,
              record_type: "exercise",
              recorded_at: new Date(startAt).toISOString(),
              source: "whoop",
              client_record_id: await stableWorkoutUuid(String(whoopId)),
              payload: {
                detail: sport,
                duration_minutes: durationMinutes,
                intensity: strain === null ? null : `WHOOP strain ${strain.toFixed(1)}`,
                distance_km: distanceKm,
                notes: noteParts.join(" · "),
                whoop_workout_id: String(whoopId),
                average_heart_rate_bpm: averageHeartRate,
                max_heart_rate_bpm: maxHeartRate,
                calories_kcal: caloriesKcal,
                percent_recorded: percentRecorded,
                start: startAt,
                end: endAt,
              },
              created_by: authData.user.id,
            });
          }
          for (let i = 0; i < exerciseRows.length; i += 100) {
            const batch = exerciseRows.slice(i, i + 100);
            const { error } = await supabase.from("health_records").upsert(batch, {
              onConflict: "profile_id,client_record_id",
            });
            if (error) {
              console.error("WHOOP exercise import failed", {
                code: error.code, message: error.message, details: error.details, hint: error.hint,
              });
              workoutImportWarning = `Health journal insert failed (${error.code ?? "unknown"}): ${error.message}`;
              break;
            }
            importedWorkouts += batch.length;
          }
          if (!workoutImportWarning) {
            workoutImportWarning = skipped > 0
              ? `Imported or refreshed ${importedWorkouts} workouts; skipped ${skipped} records with missing identifiers or timestamps.`
              : `Imported or refreshed ${importedWorkouts} of ${storedWorkouts?.length ?? 0} saved WHOOP workouts.`;
          }
        }
      }
    } catch (importError) {
      console.error("WHOOP workout import failed unexpectedly", importError);
      workoutImportWarning = "WHOOP data synced, but workout import is temporarily unavailable.";
    }

    const profileId = profile?.user_id ? String(profile.user_id) : null;
    await supabase.from("whoop_connections").update({
      whoop_user_id: profileId,
      last_synced_at: new Date().toISOString(),
      updated_at: new Date().toISOString(),
    }).eq("id", 1);

    return json({
      success: true,
      message: "WHOOP data synced. Raw health records remain in the protected database.",
      window_days: 30,
      counts: { cycles: cycles.length, recoveries: recoveries.length, sleeps: sleeps.length, workouts: workouts.length, saved_records: saved, imported_exercises: importedWorkouts },
      workout_import_warning: workoutImportWarning,
      profile_available: !!profile,
      body_measurement_available: !!body,
      synced_at: new Date().toISOString(),
    });
  } catch (error) {
    console.error("WHOOP sync error", error);
    return json({ error: error instanceof Error ? error.message : "WHOOP sync failed." }, 502);
  }
});
