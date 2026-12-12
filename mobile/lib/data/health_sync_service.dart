import 'package:supabase_flutter/supabase_flutter.dart';

import 'health_store.dart';

class HealthSyncService {
  HealthSyncService._();
  static final instance = HealthSyncService._();

  Future<HealthSyncResult> syncPending() async {
    final client = Supabase.instance.client;
    final user = client.auth.currentUser;
    if (user == null) throw StateError('Sign in before syncing health records.');

    final profile = await client
        .from('health_profiles')
        .select('id')
        .eq('owner_user_id', user.id)
        .maybeSingle();
    if (profile == null) {
      throw StateError('Your private health profile is not ready. Please try signing in again.');
    }
    final profileId = profile['id'] as String;
    final pending = await HealthStore.instance.pendingEntries(limit: 100);
    var synced = 0;
    var failed = 0;

    for (final entry in pending) {
      final clientId = entry['client_record_id'] as String;
      try {
        final payload = <String, dynamic>{
          if (entry['glucose_mg_dl'] != null) 'glucose_mg_dl': entry['glucose_mg_dl'],
          if (entry['weight_kg'] != null) 'weight_kg': entry['weight_kg'],
          if (entry['detail'] != null) 'detail': entry['detail'],
          if (entry['duration_minutes'] != null) 'duration_minutes': entry['duration_minutes'],
          if (entry['timing'] != null) 'timing': entry['timing'],
          if (entry['meal'] != null) 'meal': entry['meal'],
          if (entry['minutes_after_meal'] != null) 'minutes_after_meal': entry['minutes_after_meal'],
          if (entry['systolic_mmhg'] != null) 'systolic_mmhg': entry['systolic_mmhg'],
          if (entry['diastolic_mmhg'] != null) 'diastolic_mmhg': entry['diastolic_mmhg'],
          if (entry['pulse_bpm'] != null) 'pulse_bpm': entry['pulse_bpm'],
          if (entry['notes'] != null) 'notes': entry['notes'],
        };
        await client.from('health_records').upsert({
          'profile_id': profileId,
          'record_type': entry['type'],
          'recorded_at': entry['recorded_at'],
          'source': entry['source'] ?? 'manual',
          'client_record_id': clientId,
          'payload': payload,
          'created_by': user.id,
        }, onConflict: 'profile_id,client_record_id');
        await HealthStore.instance.markSynced(clientId, profileId);
        synced++;
      } catch (error) {
        await HealthStore.instance.markSyncError(clientId, error.toString());
        failed++;
      }
    }
    return HealthSyncResult(synced: synced, failed: failed, remaining: (await HealthStore.instance.pendingEntries()).length);
  }
}

class HealthSyncResult {
  const HealthSyncResult({required this.synced, required this.failed, required this.remaining});
  final int synced;
  final int failed;
  final int remaining;
}
