import 'package:supabase_flutter/supabase_flutter.dart';

import 'health_store.dart';
import 'health_record_codec.dart';

class HealthSyncService {
  HealthSyncService._();
  static final instance = HealthSyncService._();

  Future<int> restoreFromCloud() async {
    final client = Supabase.instance.client;
    final user = client.auth.currentUser;
    if (user == null) throw StateError('Sign in before restoring health records.');

    final profile = await client
        .from('health_profiles')
        .select('id')
        .eq('owner_user_id', user.id)
        .maybeSingle();
    if (profile == null) {
      throw StateError('Your private health profile is not ready.');
    }
    final profileId = profile['id'] as String;
    final rows = await client
        .from('health_records')
        .select('client_record_id,record_type,recorded_at,source,payload')
        .eq('profile_id', profileId)
        .order('recorded_at', ascending: false)
        .limit(1000);

    var restored = 0;
    for (final row in rows) {
      final clientId = row['client_record_id'] as String?;
      if (clientId == null) continue;
      final payload = Map<String, dynamic>.from(row['payload'] as Map? ?? {});
      await HealthStore.instance.importCloudEntry({
        'client_record_id': clientId,
        'profile_id': profileId,
        'type': row['record_type'],
        'recorded_at': row['recorded_at'],
        'source': row['source'] ?? 'manual',
        'glucose_mg_dl': payload['glucose_mg_dl'],
        'weight_kg': payload['weight_kg'],
        'detail': payload['detail'],
        'quantity': payload['quantity'],
        'quantity_unit': payload['quantity_unit'],
        'metric_name': payload['metric_name'],
        'metric_value': payload['metric_value'],
        'metric_unit': payload['metric_unit'],
        'intensity': payload['intensity'],
        'distance_km': payload['distance_km'],
        'duration_minutes': payload['duration_minutes'],
        'timing': payload['timing'],
        'meal': payload['meal'],
        'minutes_after_meal': payload['minutes_after_meal'],
        'systolic_mmhg': payload['systolic_mmhg'],
        'diastolic_mmhg': payload['diastolic_mmhg'],
        'pulse_bpm': payload['pulse_bpm'],
        'notes': payload['notes'],
        'lab_test_name': payload['lab_test_name'],
        'lab_value': payload['lab_value'],
        'lab_unit': payload['lab_unit'],
        'lab_reference_range': payload['lab_reference_range'],
        'lab_status': payload['lab_status'],
        'sync_status': 'synced',
      });
      restored++;
    }
    return restored;
  }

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
        final payload = HealthRecordCodec.payloadFromEntry(entry);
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
