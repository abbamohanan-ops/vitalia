import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'data/health_store.dart';
import 'data/health_sync_service.dart';
import 'config/app_config.dart';
import 'auth/auth_gate.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await HealthStore.instance.open();
  if (AppConfig.hasSupabase) {
    await Supabase.initialize(url: AppConfig.supabaseUrl, anonKey: AppConfig.supabaseAnonKey);
  }
  runApp(VitaliaApp(cloudConfigured: AppConfig.hasSupabase));
}

class VitaliaApp extends StatelessWidget {
  const VitaliaApp({super.key, required this.cloudConfigured});
  final bool cloudConfigured;

  @override
  Widget build(BuildContext context) {
    const sage = Color(0xFF648273);
    return MaterialApp(
      title: 'Vitalia',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: sage, surface: const Color(0xFFF7F6F1)),
        scaffoldBackgroundColor: const Color(0xFFF7F6F1),
        appBarTheme: const AppBarTheme(backgroundColor: Color(0xFFF7F6F1), elevation: 0),
        cardTheme: CardThemeData(color: Colors.white, elevation: 0, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20))),
        inputDecorationTheme: InputDecorationTheme(
          filled: true, fillColor: Colors.white,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFE4E5DD))),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFE4E5DD))),
        ),
      ),
      home: cloudConfigured ? const AuthGate(child: HomeScreen(cloudEnabled: true)) : const HomeScreen(cloudEnabled: false),
    );
  }
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.cloudEnabled});
  final bool cloudEnabled;
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<Map<String, Object?>> entries = [];
  bool loading = true;
  bool syncing = false;

  @override
  void initState() {
    super.initState();
    refresh();
  }

  Future<void> refresh() async {
    final rows = await HealthStore.instance.latestEntries();
    if (!mounted) return;
    setState(() { entries = rows; loading = false; });
  }

  Future<void> syncNow() async {
    if (syncing) return;
    setState(() => syncing = true);
    try {
      final result = await HealthSyncService.instance.syncPending();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Sync complete: ${result.synced} uploaded, ${result.failed} failed, ${result.remaining} still waiting.'),
      ));
      await refresh();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Sync unavailable: $error')));
    } finally {
      if (mounted) setState(() => syncing = false);
    }
  }

  Future<void> addEntry(String type) async {
    final saved = await showModalBottomSheet<bool>(
      context: context, isScrollControlled: true, useSafeArea: true,
      builder: (_) => EntrySheet(type: type),
    );
    if (saved == true) refresh();
  }

  @override
  Widget build(BuildContext context) {
    final today = DateFormat('EEEE, d MMMM').format(DateTime.now());
    return Scaffold(
      appBar: AppBar(
        title: const Text('vitalia', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w600, letterSpacing: -1)),
        actions: [
          IconButton(onPressed: refresh, icon: const Icon(Icons.sync), tooltip: 'Refresh local records'),
          if (widget.cloudEnabled) IconButton(
            onPressed: syncing ? null : syncNow,
            icon: syncing
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.cloud_upload_outlined),
            tooltip: 'Sync health records',
          ),
          if (widget.cloudEnabled) IconButton(
            onPressed: () => Supabase.instance.client.auth.signOut(),
            icon: const Icon(Icons.logout),
            tooltip: 'Sign out',
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: refresh,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          children: [
            Text(today.toUpperCase(), style: Theme.of(context).textTheme.labelSmall?.copyWith(letterSpacing: 1.5, color: Colors.black54)),
            const SizedBox(height: 8),
            Text('Your health,\none step at a time.', style: Theme.of(context).textTheme.headlineLarge?.copyWith(fontWeight: FontWeight.w500, height: 1.12)),
            const SizedBox(height: 22),
            Card(child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('QUICK HEALTH LOG', style: TextStyle(fontSize: 11, letterSpacing: 1.4, fontWeight: FontWeight.bold, color: Color(0xFF648273))),
                const SizedBox(height: 14),
                Row(children: [
                  Expanded(child: _QuickAction(icon: Icons.bloodtype_outlined, title: 'Add glucose', onTap: () => addEntry('glucose'))),
                  const SizedBox(width: 10),
                  Expanded(child: _QuickAction(icon: Icons.favorite_border, title: 'Add blood pressure', onTap: () => addEntry('blood_pressure'))),
                ]),
                const SizedBox(height: 10),
                SizedBox(width: double.infinity, child: OutlinedButton.icon(onPressed: () => addEntry('weight'), icon: const Icon(Icons.monitor_weight_outlined), label: const Text('Add weight'))),
                const SizedBox(height: 10),
                Row(children: [
                  Expanded(child: OutlinedButton.icon(onPressed: () => addEntry('meal'), icon: const Icon(Icons.restaurant_outlined), label: const Text('Log meal'))),
                  const SizedBox(width: 10),
                  Expanded(child: OutlinedButton.icon(onPressed: () => addEntry('exercise'), icon: const Icon(Icons.directions_walk_outlined), label: const Text('Log activity'))),
                ]),
                const SizedBox(height: 8),
                SizedBox(width: double.infinity, child: OutlinedButton.icon(onPressed: () => addEntry('symptom'), icon: const Icon(Icons.note_alt_outlined), label: const Text('Record a symptom'))),
                const SizedBox(height: 8),
                Row(children: [
                  Expanded(child: OutlinedButton.icon(onPressed: () => addEntry('lab_result'), icon: const Icon(Icons.biotech_outlined), label: const Text('Add lab result'))),
                  const SizedBox(width: 10),
                  Expanded(child: OutlinedButton.icon(onPressed: () => addEntry('note'), icon: const Icon(Icons.edit_note_outlined), label: const Text('Add note'))),
                ]),
              ]),
            )),
            const SizedBox(height: 18),
            Row(children: [
              Text('Recent health entries', style: Theme.of(context).textTheme.titleLarge),
              const Spacer(),
              TextButton(onPressed: refresh, child: const Text('Refresh')),
            ]),
            if (loading) const Center(child: Padding(padding: EdgeInsets.all(28), child: CircularProgressIndicator()))
            else if (entries.isEmpty)
              const Card(child: Padding(padding: EdgeInsets.all(20), child: Text('Your health entries will appear here. Add a reading, meal, or activity to begin.')))
            else
              ...entries.map((entry) => _EntryTile(entry: entry)),
            const SizedBox(height: 16),
            Text(
              widget.cloudEnabled
                  ? 'Signed in. Use the cloud button to securely back up saved health entries.'
                  : 'Local-only mode: add --dart-define=SUPABASE_URL=... and --dart-define=SUPABASE_ANON_KEY=... to enable private sign-in and cloud features.',
              style: const TextStyle(color: Colors.black54, fontSize: 12, height: 1.5),
            ),
          ],
        ),
      ),
    );
  }
}

class _QuickAction extends StatelessWidget {
  const _QuickAction({required this.icon, required this.title, required this.onTap});
  final IconData icon;
  final String title;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => InkWell(
    borderRadius: BorderRadius.circular(14), onTap: onTap,
    child: Container(
      constraints: const BoxConstraints(minHeight: 112),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: const Color(0xFFEEF2EC), borderRadius: BorderRadius.circular(14)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        Icon(icon, color: const Color(0xFF547665), size: 27),
        Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
        const Align(alignment: Alignment.bottomRight, child: Icon(Icons.add_circle, color: Color(0xFF648273))),
      ]),
    ),
  );
}

class _EntryTile extends StatelessWidget {
  const _EntryTile({required this.entry});
  final Map<String, Object?> entry;
  @override
  Widget build(BuildContext context) {
    final type = entry['type'] as String;
    final time = DateTime.parse(entry['recorded_at'] as String).toLocal();
    final title = switch (type) {
      'glucose' => 'Blood glucose',
      'blood_pressure' => 'Blood pressure',
      'weight' => 'Weight',
      'meal' => 'Meal',
      'exercise' => 'Activity',
      'symptom' => 'Symptom',
      'lab_result' => 'Lab result',
      'note' => 'Health note',
      _ => 'Health record',
    };
    final value = type == 'glucose'
      ? '${entry['glucose_mg_dl']} mg/dL'
      : type == 'blood_pressure'
        ? '${entry['systolic_mmhg']}/${entry['diastolic_mmhg']} mmHg · ${entry['pulse_bpm'] ?? '—'} bpm'
        : type == 'weight' ? '${entry['weight_kg']} kg'
      : type == 'exercise' ? '${entry['duration_minutes'] ?? '—'} min'
      : type == 'lab_result' ? '${entry['lab_test_name'] ?? 'Lab'}: ${entry['lab_value'] ?? '—'} ${entry['lab_unit'] ?? ''}'
      : (entry['detail'] as String? ?? 'Entry');
    return Card(child: ListTile(
      leading: CircleAvatar(backgroundColor: const Color(0xFFEEF2EC), child: Icon(type == 'glucose' ? Icons.bloodtype_outlined : type == 'blood_pressure' ? Icons.favorite_border : type == 'weight' ? Icons.monitor_weight_outlined : type == 'meal' ? Icons.restaurant_outlined : type == 'symptom' || type == 'note' ? Icons.note_alt_outlined : type == 'lab_result' ? Icons.biotech_outlined : Icons.directions_walk_outlined, color: const Color(0xFF547665))),
      title: Text(title), subtitle: Text(DateFormat('d MMM, h:mm a').format(time)),
      trailing: Text(value, style: const TextStyle(fontWeight: FontWeight.w600)),
    ));
  }
}

class EntrySheet extends StatefulWidget {
  const EntrySheet({super.key, required this.type});
  final String type;
  @override
  State<EntrySheet> createState() => _EntrySheetState();
}

class _EntrySheetState extends State<EntrySheet> {
  final formKey = GlobalKey<FormState>();
  final glucose = TextEditingController();
  final systolic = TextEditingController();
  final diastolic = TextEditingController();
  final pulse = TextEditingController();
  final weight = TextEditingController();
  final notes = TextEditingController();
  final detail = TextEditingController();
  final duration = TextEditingController();
  final labTestName = TextEditingController();
  final labValue = TextEditingController();
  final labUnit = TextEditingController();
  final labRange = TextEditingController();
  final labStatus = TextEditingController();
  String meal = 'Lunch';
  String timing = 'After meal';
  String interval = '120';
  bool saving = false;

  bool get isGlucose => widget.type == 'glucose';
  bool get isWeight => widget.type == 'weight';
  bool get isMeal => widget.type == 'meal';
  bool get isExercise => widget.type == 'exercise';
  bool get isSymptom => widget.type == 'symptom';
  bool get isLabResult => widget.type == 'lab_result';
  bool get isNote => widget.type == 'note';

  @override
  void dispose() {
    glucose.dispose(); systolic.dispose(); diastolic.dispose(); pulse.dispose(); weight.dispose(); notes.dispose(); detail.dispose(); duration.dispose();
    labTestName.dispose(); labValue.dispose(); labUnit.dispose(); labRange.dispose(); labStatus.dispose();
    super.dispose();
  }

  String? positiveInteger(String? value) {
    final n = int.tryParse(value ?? '');
    if (n == null || n <= 0) return 'Enter whole minutes greater than zero';
    return null;
  }

  String? positiveNumber(String? value, {bool optional = false}) {
    if (optional && (value == null || value.trim().isEmpty)) return null;
    final n = num.tryParse(value ?? '');
    if (n == null || n <= 0) return 'Enter a valid positive number';
    return null;
  }

  Future<void> save() async {
    if (!formKey.currentState!.validate()) return;
    setState(() => saving = true);
    // Capture the timestamp at the moment the user saves the reading.
    final capturedAt = DateTime.now().toUtc();
    if (isGlucose) {
      await HealthStore.instance.addGlucose(
        value: double.parse(glucose.text), timing: timing, meal: meal,
        minutesAfterMeal: timing == 'After meal' ? int.parse(interval) : null,
        notes: notes.text.trim(), recordedAt: capturedAt,
      );
    } else if (isWeight) {
      await HealthStore.instance.addWeight(value: double.parse(weight.text), notes: notes.text.trim(), recordedAt: capturedAt);
    } else if (isMeal) {
      await HealthStore.instance.addMeal(detail: detail.text.trim(), notes: notes.text.trim(), recordedAt: capturedAt);
    } else if (isExercise) {
      await HealthStore.instance.addExercise(detail: detail.text.trim(), durationMinutes: int.parse(duration.text), notes: notes.text.trim(), recordedAt: capturedAt);
    } else if (isSymptom) {
      await HealthStore.instance.addSymptom(detail: detail.text.trim(), notes: notes.text.trim(), recordedAt: capturedAt);
    } else if (isNote) {
      await HealthStore.instance.addNote(detail: detail.text.trim(), notes: notes.text.trim(), recordedAt: capturedAt);
    } else if (isLabResult) {
      await HealthStore.instance.addLabResult(
        testName: labTestName.text.trim(), value: labValue.text.trim(),
        unit: labUnit.text.trim(), referenceRange: labRange.text.trim(),
        status: labStatus.text.trim(), notes: notes.text.trim(), recordedAt: capturedAt,
      );
    } else {
      await HealthStore.instance.addBloodPressure(
        systolic: int.parse(systolic.text), diastolic: int.parse(diastolic.text),
        pulse: pulse.text.trim().isEmpty ? null : int.parse(pulse.text),
        notes: notes.text.trim(), recordedAt: capturedAt,
      );
    }
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 12, 20, bottom + 24),
      child: SingleChildScrollView(child: Form(
        key: formKey,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Center(child: Container(width: 38, height: 4, decoration: BoxDecoration(color: Colors.black26, borderRadius: BorderRadius.circular(8)))),
          const SizedBox(height: 18),
          Text(isGlucose ? 'Add glucose reading' : isWeight ? 'Add weight' : isMeal ? 'Log a meal' : isExercise ? 'Log activity' : isSymptom ? 'Record a symptom' : isLabResult ? 'Add lab result' : isNote ? 'Add health note' : 'Add blood pressure', style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 6),
          Text('Recorded automatically: ${DateFormat('d MMM yyyy, h:mm a').format(DateTime.now())}', style: const TextStyle(color: Colors.black54, fontSize: 12)),
          const SizedBox(height: 18),
          if (isMeal || isSymptom || isNote) ...[
            _field(isMeal ? 'What did you eat?' : isSymptom ? 'What are you experiencing?' : 'Note', detail, validator: (v) => (v == null || v.trim().isEmpty) ? 'Please add a description' : null),
          ] else if (isLabResult) ...[
            _field('Test name (e.g. HbA1c)', labTestName, validator: (v) => (v == null || v.trim().isEmpty) ? 'Enter the test name' : null),
            const SizedBox(height: 12),
            _field('Result value', labValue, validator: (v) => (v == null || v.trim().isEmpty) ? 'Enter the result' : null),
            const SizedBox(height: 12),
            _field('Unit (optional)', labUnit),
            const SizedBox(height: 12),
            _field('Reference range (optional)', labRange),
            const SizedBox(height: 12),
            _field('Lab status (optional, e.g. normal/high)', labStatus),
          ] else if (isExercise) ...[
            _field('Activity (e.g. walking, cycling)', detail, validator: (v) => (v == null || v.trim().isEmpty) ? 'Please enter an activity' : null),
            const SizedBox(height: 12),
            _field('Duration (minutes)', duration, validator: positiveInteger),
          ] else if (isWeight) ...[
            _field('Weight (kg)', weight, validator: positiveNumber, decimal: true),
          ] else if (isGlucose) ...[
            _field('Glucose (mg/dL)', glucose, validator: positiveNumber, decimal: true),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(value: timing, decoration: const InputDecoration(labelText: 'Measurement timing'), items: ['Fasting','Before meal','After meal','Random'].map((x) => DropdownMenuItem(value: x, child: Text(x))).toList(), onChanged: (v) => setState(() => timing = v!)),
            if (timing != 'Fasting' && timing != 'Random') ...[
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(value: meal, decoration: const InputDecoration(labelText: 'Meal'), items: ['Breakfast','Lunch','Dinner','Snack'].map((x) => DropdownMenuItem(value: x, child: Text(x))).toList(), onChanged: (v) => setState(() => meal = v!)),
            ],
            if (timing == 'After meal') ...[
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(value: interval, decoration: const InputDecoration(labelText: 'Time after meal'), items: const {'60':'1 hour','90':'1.5 hours','120':'2 hours','180':'3 hours'}.entries.map((e) => DropdownMenuItem(value: e.key, child: Text(e.value))).toList(), onChanged: (v) => setState(() => interval = v!)),
            ],
          ] else ...[
            _field('Systolic (mmHg)', systolic, validator: positiveNumber),
            const SizedBox(height: 12),
            _field('Diastolic (mmHg)', diastolic, validator: positiveNumber),
            const SizedBox(height: 12),
            _field('Pulse (bpm, optional)', pulse, validator: (v) => positiveNumber(v, optional: true)),
          ],
          const SizedBox(height: 12),
          TextFormField(controller: notes, maxLines: 2, decoration: const InputDecoration(labelText: 'Notes (optional)')),
          const SizedBox(height: 18),
          SizedBox(width: double.infinity, child: FilledButton(onPressed: saving ? null : save, child: Text(saving ? 'Saving…' : (isMeal || isExercise || isSymptom || isNote || isLabResult) ? 'Save entry' : 'Save reading'))),
        ]),
      )),
    );
  }

  Widget _field(String label, TextEditingController controller, {String? Function(String?)? validator, bool decimal = false}) =>
    TextFormField(controller: controller, keyboardType: TextInputType.numberWithOptions(decimal: decimal), validator: validator, decoration: InputDecoration(labelText: label));
}
