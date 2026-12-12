class HealthRecordCodec {
  const HealthRecordCodec._();

  static String utcTimestamp(DateTime value) => value.toUtc().toIso8601String();

  static Map<String, dynamic> payloadFromEntry(Map<String, Object?> entry) => {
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
    if (entry['lab_test_name'] != null) 'lab_test_name': entry['lab_test_name'],
    if (entry['lab_value'] != null) 'lab_value': entry['lab_value'],
    if (entry['lab_unit'] != null) 'lab_unit': entry['lab_unit'],
    if (entry['lab_reference_range'] != null) 'lab_reference_range': entry['lab_reference_range'],
    if (entry['lab_status'] != null) 'lab_status': entry['lab_status'],
  };
}
