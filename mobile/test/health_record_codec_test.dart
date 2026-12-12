import 'package:flutter_test/flutter_test.dart';
import 'package:vitalia_mobile/data/health_record_codec.dart';

void main() {
  group('HealthRecordCodec', () {
    test('normalizes recorded timestamps to UTC', () {
      final local = DateTime.parse('2026-12-13T09:30:00+05:30');
      expect(
        HealthRecordCodec.utcTimestamp(local),
        '2026-12-13T04:00:00.000Z',
      );
    });

    test('keeps glucose details in the cloud payload', () {
      final payload = HealthRecordCodec.payloadFromEntry({
        'glucose_mg_dl': 155.0,
        'timing': 'After meal',
        'meal': 'Dinner',
        'minutes_after_meal': 120,
        'notes': 'Manual meter reading',
        'pulse_bpm': null,
      });

      expect(payload, {
        'glucose_mg_dl': 155.0,
        'timing': 'After meal',
        'meal': 'Dinner',
        'minutes_after_meal': 120,
        'notes': 'Manual meter reading',
      });
      expect(payload.containsKey('pulse_bpm'), isFalse);
    });

    test('keeps blood pressure fields and optional pulse', () {
      final payload = HealthRecordCodec.payloadFromEntry({
        'systolic_mmhg': 118,
        'diastolic_mmhg': 76,
        'pulse_bpm': 72,
      });

      expect(payload['systolic_mmhg'], 118);
      expect(payload['diastolic_mmhg'], 76);
      expect(payload['pulse_bpm'], 72);
    });

    test('keeps exercise and symptom details', () {
      final exercise = HealthRecordCodec.payloadFromEntry({
        'detail': 'Walking',
        'duration_minutes': 35,
      });
      final symptom = HealthRecordCodec.payloadFromEntry({
        'detail': 'Mild headache',
        'notes': 'Resolved after rest',
      });

      expect(exercise, {'detail': 'Walking', 'duration_minutes': 35});
      expect(symptom, {
        'detail': 'Mild headache',
        'notes': 'Resolved after rest',
      });
    });

    test('keeps lab result fields in the cloud payload', () {
      final payload = HealthRecordCodec.payloadFromEntry({
        'lab_test_name': 'HbA1c', 'lab_value': '6.2', 'lab_unit': '%',
        'lab_reference_range': 'Below 5.7%', 'lab_status': 'Above range',
        'notes': 'Collected at clinic',
      });
      expect(payload, {
        'lab_test_name': 'HbA1c', 'lab_value': '6.2', 'lab_unit': '%',
        'lab_reference_range': 'Below 5.7%', 'lab_status': 'Above range',
        'notes': 'Collected at clinic',
      });
    });

    test('keeps general note details in the cloud payload', () {
      expect(HealthRecordCodec.payloadFromEntry({'detail': 'Discuss results with doctor'}),
        {'detail': 'Discuss results with doctor'});
    });

    test('does not add absent fields to a payload', () {
      expect(HealthRecordCodec.payloadFromEntry({}), isEmpty);
    });
  });
}
