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
  await HealthStore.instance.ensureKnownGlucoseReading();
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
  String historyFilter = 'all';
  int selectedTab = 0;

  @override
  void initState() {
    super.initState();
    refresh();
  }

  Future<void> refresh() async {
    if (widget.cloudEnabled && Supabase.instance.client.auth.currentUser != null) {
      try {
        await HealthSyncService.instance.restoreFromCloud();
      } catch (_) {
        // Keep local history visible if cloud restore is temporarily unavailable.
      }
    }
    final rows = await HealthStore.instance.latestEntries(limit: 500);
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
    final visibleEntries = historyFilter == 'all'
        ? entries
        : entries.where((entry) => entry['type'] == historyFilter).toList();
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
      body: selectedTab == 0 ? RefreshIndicator(
        onRefresh: refresh,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          children: [
            _HomeWelcome(dateLabel: today, entryCount: entries.length, onRefresh: refresh),
            const SizedBox(height: 16),
            _HealthOverview(entries: entries),
            const SizedBox(height: 14),
            _DailyInsights(entries: entries),
            const SizedBox(height: 14),
            _HealthTrends(entries: entries),
            const SizedBox(height: 18),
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
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'all', label: Text('All')),
                ButtonSegment(value: 'glucose', label: Text('Glucose')),
                ButtonSegment(value: 'blood_pressure', label: Text('BP')),
                ButtonSegment(value: 'weight', label: Text('Weight')),
              ],
              selected: {historyFilter},
              onSelectionChanged: (selection) => setState(() => historyFilter = selection.first),
              showSelectedIcon: false,
            ),
            const SizedBox(height: 10),
            if (loading) const Center(child: Padding(padding: EdgeInsets.all(28), child: CircularProgressIndicator()))
            else if (visibleEntries.isEmpty)
              Card(child: Padding(padding: const EdgeInsets.all(20), child: Text(
                entries.isEmpty
                    ? 'Your health entries will appear here. Add a reading, meal, or activity to begin.'
                    : 'No ${historyFilter == 'blood_pressure' ? 'blood pressure' : historyFilter} entries yet.',
              )))
            else
              ...visibleEntries.map((entry) => _EntryTile(entry: entry)),
            const SizedBox(height: 16),
            Text(
              widget.cloudEnabled
                  ? 'Signed in. Use the cloud button to securely back up saved health entries.'
                  : 'Local-only mode: add --dart-define=SUPABASE_URL=... and --dart-define=SUPABASE_ANON_KEY=... to enable private sign-in and cloud features.',
              style: const TextStyle(color: Colors.black54, fontSize: 12, height: 1.5),
            ),
          ],
        ),
      ) : selectedTab == 1 ? _HistoryScreen(entries: entries, loading: loading, onRefresh: refresh) : selectedTab == 2 ? _LoggingScreen(onAdd: addEntry, entries: entries) : selectedTab == 3 ? const _NutritionScreen() : selectedTab == 4 ? _ActivityScreen(entries: entries, loading: loading, onRefresh: refresh) : _WhoopScreen(onSynced: refresh),
      bottomNavigationBar: NavigationBar(
        selectedIndex: selectedTab,
        onDestinationSelected: (i) => setState(() => selectedTab = i),
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        height: 72,
        indicatorColor: const Color(0xFFDDE9E0),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home_rounded), label: 'Home'),
          NavigationDestination(icon: Icon(Icons.monitor_heart_outlined), selectedIcon: Icon(Icons.monitor_heart), label: 'Health'),
          NavigationDestination(icon: Icon(Icons.add_circle_outline), selectedIcon: Icon(Icons.add_circle), label: 'Log'),
          NavigationDestination(icon: Icon(Icons.restaurant_menu_outlined), selectedIcon: Icon(Icons.restaurant_menu), label: 'Nutrition'),
          NavigationDestination(icon: Icon(Icons.directions_run_outlined), selectedIcon: Icon(Icons.directions_run), label: 'Activity'),
          NavigationDestination(icon: Icon(Icons.watch_outlined), selectedIcon: Icon(Icons.watch), label: 'WHOOP'),
        ],
      ),
    );
  }
}


class _HomeWelcome extends StatelessWidget {
  const _HomeWelcome({required this.dateLabel, required this.entryCount, required this.onRefresh});
  final String dateLabel;
  final int entryCount;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      gradient: const LinearGradient(
        begin: Alignment.topLeft, end: Alignment.bottomRight,
        colors: [Color(0xFF345B4B), Color(0xFF648273)],
      ),
      borderRadius: BorderRadius.circular(24),
    ),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        const Text('VITALIA', style: TextStyle(color: Colors.white70, fontSize: 11, letterSpacing: 2, fontWeight: FontWeight.w700)),
        const Spacer(),
        IconButton(
          onPressed: onRefresh,
          tooltip: 'Refresh dashboard',
          icon: const Icon(Icons.refresh_rounded, color: Colors.white),
          visualDensity: VisualDensity.compact,
        ),
      ]),
      Text(dateLabel, style: const TextStyle(color: Colors.white70, fontSize: 13)),
      const SizedBox(height: 10),
      const Text('Your health,\nin one clear view.', style: TextStyle(color: Colors.white, fontSize: 27, height: 1.12, fontWeight: FontWeight.w600, letterSpacing: -0.5)),
      const SizedBox(height: 16),
      Row(children: [
        const Icon(Icons.insights_outlined, color: Colors.white70, size: 17),
        const SizedBox(width: 7),
        Text('$entryCount health records saved', style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w500)),
      ]),
    ]),
  );
}

class _DailyInsights extends StatelessWidget {
  const _DailyInsights({required this.entries});
  final List<Map<String, Object?>> entries;

  @override
  Widget build(BuildContext context) {
    final counts = <String, int>{};
    for (final entry in entries) {
      final type = '${entry['type'] ?? 'other'}';
      counts[type] = (counts[type] ?? 0) + 1;
    }
    final categories = [
      ('Glucose', 'glucose', Icons.bloodtype_outlined),
      ('Blood pressure', 'blood_pressure', Icons.favorite_border),
      ('Weight', 'weight', Icons.monitor_weight_outlined),
      ('Meals', 'meal', Icons.restaurant_outlined),
      ('Activity', 'exercise', Icons.directions_walk_outlined),
      ('Labs', 'lab_result', Icons.biotech_outlined),
    ];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('YOUR HEALTH JOURNAL', style: TextStyle(fontSize: 11, letterSpacing: 1.4, fontWeight: FontWeight.bold, color: Color(0xFF648273))),
          const SizedBox(height: 5),
          Text('Insights start with consistent records.', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          const Text('A simple view of what you have logged so far. As your history grows, Vitalia can help you explore patterns.', style: TextStyle(color: Colors.black54, fontSize: 12, height: 1.45)),
          const SizedBox(height: 14),
          Wrap(spacing: 8, runSpacing: 8, children: categories.map((item) {
            final count = counts[item.$2] ?? 0;
            return Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
              decoration: BoxDecoration(color: const Color(0xFFF3F5F0), borderRadius: BorderRadius.circular(12)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(item.$3, size: 16, color: const Color(0xFF547665)),
                const SizedBox(width: 6),
                Text(item.$1, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w500)),
                const SizedBox(width: 6),
                Text('$count', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF547665))),
              ]),
            );
          }).toList()),
        ]),
      ),
    );
  }
}

class _HistoryScreen extends StatelessWidget {
 const _HistoryScreen({required this.entries,required this.loading,required this.onRefresh});
 final List<Map<String,Object?>> entries; final bool loading; final Future<void> Function() onRefresh;
 @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('Health history')),body:RefreshIndicator(onRefresh:onRefresh,child:loading?const Center(child:CircularProgressIndicator()):entries.isEmpty?ListView(children:const [Padding(padding:EdgeInsets.all(24),child:Text('Your saved health records will appear here.'))]):ListView(padding:const EdgeInsets.all(16),children:entries.map((e)=>_EntryTile(entry:e)).toList())));
}

class _LoggingScreen extends StatelessWidget {
  const _LoggingScreen({required this.onAdd, required this.entries});
  final Future<void> Function(String) onAdd;
  final List<Map<String, Object?>> entries;

  @override
  Widget build(BuildContext context) {
    final actions = [
      ('Blood glucose', 'glucose', Icons.bloodtype_outlined, 'Fasting, before or after meals'),
      ('Blood pressure', 'blood_pressure', Icons.favorite_border, 'Systolic, diastolic and optional pulse'),
      ('Weight', 'weight', Icons.monitor_weight_outlined, 'Track weight over time'),
      ('Other health metric', 'vital_metric', Icons.health_and_safety_outlined, 'Temperature, oxygen, pulse and more'),
      ('Meal / food', 'meal', Icons.restaurant_outlined, 'Log food and quantity'),
      ('Exercise', 'exercise', Icons.directions_run_outlined, 'Activity, duration and intensity'),
      ('Symptoms', 'symptom', Icons.note_alt_outlined, 'Record how you are feeling'),
      ('Lab result', 'lab_result', Icons.biotech_outlined, 'Add a test result'),
      ('Health note', 'note', Icons.edit_note_outlined, 'Anything else to remember'),
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('Health logging')),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 28), children: [
        Text('Record your day', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w600)),
        const SizedBox(height: 5),
        const Text('Each entry is saved on this device first and can sync to your private health history.', style: TextStyle(color: Colors.black54)),
        const SizedBox(height: 18),
        ...actions.map((a) => Card(child: ListTile(
          leading: CircleAvatar(backgroundColor: const Color(0xFFEEF2EC), child: Icon(a.$3, color: const Color(0xFF547665))),
          title: Text(a.$1, style: const TextStyle(fontWeight: FontWeight.w600)),
          subtitle: Text(a.$4),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => onAdd(a.$2),
        ))),
        const SizedBox(height: 16),
        Text('Recent logs · ${entries.length}', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        ...entries.take(8).map((entry) => _EntryTile(entry: entry)),
      ]),
    );
  }
}

class _NutritionScreen extends StatelessWidget {
 const _NutritionScreen();
 @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('Nutrition')),body:ListView(padding:const EdgeInsets.all(18),children:[
 Text('A steady, nourishing routine',style:Theme.of(context).textTheme.headlineSmall),
 const Text('Flexible meal-planning guidance, not a prescribed medical diet.'),
 _PlanCard(title:'Breakfast · 9:30 AM',subtitle:'Kerala-style balanced plate',items:['Egg or another tolerated protein','Vegetables or sambar','A measured portion of puttu, idli, dosa or oats']),
 _PlanCard(title:'Mid-morning · 11:30 AM',subtitle:'Small snack',items:['A whole fruit portion','A few nuts, if tolerated']),
 _PlanCard(title:'Lunch · 1:30 PM',subtitle:'Main meal',items:['Fish or chicken, if tolerated','Non-starchy vegetables','A measured serving of brown/red rice']),
 _PlanCard(title:'Evening · 4:30 PM',subtitle:'Snack',items:['Unsweetened curd if tolerated, or nuts','Water']),
 _PlanCard(title:'Dinner · 8:00–8:30 PM',subtitle:'Balanced evening meal',items:['Protein with cooked vegetables','A moderate portion of whole grain or millet']),
 const Text('Avoid known allergens and foods that trigger symptoms. Discuss pregnancy planning and major dietary changes with your clinician.',style:TextStyle(fontSize:12,color:Colors.black54)),
 ]));
}
class _ActivityScreen extends StatelessWidget {
 const _ActivityScreen({required this.entries, required this.loading, required this.onRefresh});
 final List<Map<String, Object?>> entries;
 final bool loading;
 final Future<void> Function() onRefresh;

 @override
 Widget build(BuildContext context) {
   final exercises = entries.where((entry) => entry['type'] == 'exercise').toList()
     ..sort((a, b) => DateTime.parse(b['recorded_at'] as String).compareTo(DateTime.parse(a['recorded_at'] as String)));
   return Scaffold(
     appBar: AppBar(
       title: const Text('Movement & exercise'),
       actions: [IconButton(onPressed: onRefresh, icon: const Icon(Icons.refresh), tooltip: 'Refresh activity history')],
     ),
     body: RefreshIndicator(
       onRefresh: onRefresh,
       child: ListView(padding: const EdgeInsets.all(18), children: [
         Text('Your activity history', style: Theme.of(context).textTheme.headlineSmall),
         const SizedBox(height: 5),
         const Text('Manual exercise logs and workouts imported from connected devices appear here.'),
         const SizedBox(height: 12),
         if (loading)
           const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator()))
         else if (exercises.isEmpty)
           const Card(child: Padding(
             padding: EdgeInsets.all(18),
             child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
               Text('No activities recorded yet', style: TextStyle(fontWeight: FontWeight.w600)),
               SizedBox(height: 6),
               Text('Log an exercise or refresh after syncing WHOOP. Your imported workouts will appear in this list.'),
             ]),
           ))
         else ...[
           Text('${exercises.length} recorded activities', style: Theme.of(context).textTheme.titleMedium),
           const SizedBox(height: 8),
           ...exercises.map((entry) => _EntryTile(entry: entry)),
         ],
         const SizedBox(height: 22),
         Text('Build a consistent movement routine', style: Theme.of(context).textTheme.titleLarge),
         const Text('Start comfortably and adapt to energy, symptoms, recovery and clinician advice. Increase gradually.'),
         _PlanCard(title:'Daily movement',subtitle:'Gentle baseline',items:['Short walks spread across the day','Break up long sitting periods','Choose a conversational pace']),
         _PlanCard(title:'Strength · 2 days per week',subtitle:'Beginner options',items:['Sit-to-stand from a stable chair','Wall push-ups','Light resistance-band rows','Stop for pain, dizziness or unusual breathlessness']),
         _PlanCard(title:'Recovery',subtitle:'Rest is part of training',items:['Allow easier days after harder sessions','Keep a consistent sleep routine','Record how you felt after activity']),
       ]),
     ),
   );
 }
}
class _PlanCard extends StatelessWidget {
 const _PlanCard({required this.title,required this.subtitle,required this.items});
 final String title,subtitle; final List<String> items;
 @override Widget build(BuildContext context)=>Card(child:Padding(padding:const EdgeInsets.all(16),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
 Text(title,style:const TextStyle(fontWeight:FontWeight.w700,fontSize:16)),Text(subtitle,style:const TextStyle(color:Color(0xFF648273),fontSize:12)),const SizedBox(height:8),
 ...items.map((item)=>Padding(padding:const EdgeInsets.only(bottom:6),child:Row(crossAxisAlignment:CrossAxisAlignment.start,children:[const Text('•  '),Expanded(child:Text(item))]))),
 ])));
}
class _WhoopScreen extends StatefulWidget {
  const _WhoopScreen({required this.onSynced});
  final Future<void> Function() onSynced;
  @override
  State<_WhoopScreen> createState() => _WhoopScreenState();
}

class _WhoopScreenState extends State<_WhoopScreen> {
  late Future<dynamic> dashboard;
  String section = 'Overview';
  String? workoutImportReport;

  @override
  void initState() {
    super.initState();
    dashboard = _load();
  }

  Future<dynamic> _load() async {
    if (!AppConfig.hasSupabase || Supabase.instance.client.auth.currentUser == null) {
      throw StateError('Sign in to Vitalia to view WHOOP data.');
    }
    final syncResponse = await Supabase.instance.client.functions.invoke('whoop-sync', method: HttpMethod.post);
    final syncData = syncResponse.data is Map ? Map<String, dynamic>.from(syncResponse.data as Map) : <String, dynamic>{};
    final counts = syncData['counts'] is Map ? Map<String, dynamic>.from(syncData['counts'] as Map) : <String, dynamic>{};
    if (mounted) setState(() {
      workoutImportReport = 'WHOOP workouts: ${counts['workouts'] ?? '—'} received · ${counts['imported_exercises'] ?? '—'} copied to Activity. ${syncData['workout_import_warning'] ?? ''}';
    });
    await widget.onSynced();
    final response = await Supabase.instance.client.functions.invoke('whoop-dashboard');
    return response.data;
  }

  Future<void> _refresh() async {
    setState(() => dashboard = _load());
    try { await dashboard; } catch (_) {}
  }

  Map<String, dynamic> _map(dynamic value) =>
      value is Map ? Map<String, dynamic>.from(value) : <String, dynamic>{};

  List<Map<String, dynamic>> _list(dynamic value) => value is List
      ? value.whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList()
      : <Map<String, dynamic>>[];

  String _value(dynamic value, String suffix) {
    if (value == null) return '—';
    if (value is num && value % 1 != 0) return '${value.toStringAsFixed(1)}$suffix';
    return '$value$suffix';
  }

  Widget _metric(String label, dynamic value, String unit, String note) =>
      _MetricTile(label: label, value: _value(value, unit), detail: note);

  Widget _sectionHeading(String title, String subtitle) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(title, style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 4),
      Text(subtitle, style: const TextStyle(color: Colors.black54, height: 1.4)),
    ]),
  );

  Widget _sectionBody(Map<String, dynamic> data) {
    final latest = _map(data['latest']);
    final recovery = _map(latest['recovery']);
    final sleep = _map(latest['sleep']);
    final cycle = _map(latest['cycle']);
    final trends = _map(data['trends']);
    final recoveryTrend = _list(trends['recovery']);
    final sleepTrend = _list(trends['sleep']);
    final cycleTrend = _list(trends['cycles']);
    final workouts = _list(data['workouts']);

    switch (section) {
      case 'Recovery':
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _sectionHeading('Recovery & health signals', 'Use your own multi-day baseline and how you feel. These wearable estimates are not clinical measurements.'),
          _metric('Recovery score', recovery['recovery'], '%', 'WHOOP daily recovery estimate.'),
          _metric('Heart rate variability', recovery['hrv'], ' ms', 'Compare with your personal baseline; there is no universal target.'),
          _metric('Resting heart rate', recovery['rhr'], ' bpm', 'A multi-day pattern is more useful than one reading.'),
          _metric('Blood oxygen (SpO₂)', recovery['spo2'], '%', 'Wearable-estimated oxygen saturation, when recorded. Not a diagnostic reading.'),
          _metric('Respiratory rate', recovery['respiratoryRate'], ' rpm', 'Compare with your usual overnight pattern.'),
          _metric('Skin temperature variation', recovery['skinTemp'], ' °C', 'A change from your baseline, not core body temperature.'),
          _WhoopTrendCard(title: 'Recovery history', records: recoveryTrend, valueKey: 'recovery', unit: '%'),
          _WhoopTrendCard(title: 'HRV history', records: recoveryTrend, valueKey: 'hrv', unit: ' ms'),
          _WhoopTrendCard(title: 'Resting heart rate history', records: recoveryTrend, valueKey: 'rhr', unit: ' bpm'),
        ]);
      case 'Sleep':
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _sectionHeading('Sleep & consistency', 'Explore time asleep, sleep efficiency and sleep stages where WHOOP has supplied them.'),
          _metric('Sleep performance', sleep['performance'], '%', 'Estimated sleep need achieved, not a clinical sleep-quality score.'),
          _metric('Time asleep', sleep['durationHours'], ' hours', 'Uses total sleep time, not time spent in bed.'),
          _metric('Sleep efficiency', sleep['efficiency'], '%', 'WHOOP estimate of time asleep relative to time in bed.'),
          _metric('Sleep consistency', sleep['consistency'], '%', 'WHOOP estimate of consistency with your sleep schedule.'),
          _metric('Respiratory rate', sleep['respiratoryRate'], ' rpm', 'Overnight estimate; compare with your personal trend.'),
          _metric('Awake time', sleep['awakeHours'], ' hours', 'Estimated awake time during the sleep period.'),
          _metric('Sleep disturbances', sleep['disturbances'], '', 'Count recorded by WHOOP, when available.'),
          _metric('Light sleep', sleep['lightHours'], ' hours', 'Estimated light-sleep stage duration.'),
          _metric('Deep sleep', sleep['deepHours'], ' hours', 'Estimated slow-wave sleep duration.'),
          _metric('REM sleep', sleep['remHours'], ' hours', 'Estimated REM-sleep duration.'),
          _WhoopTrendCard(title: 'Sleep performance history', records: sleepTrend, valueKey: 'performance', unit: '%'),
          _WhoopTrendCard(title: 'Sleep duration history', records: sleepTrend, valueKey: 'durationHours', unit: ' hours'),
          const Card(child: Padding(padding: EdgeInsets.all(16), child: Text('Wearable sleep stages and awakenings are estimates, not a clinical sleep study. Consider sleep duration, regularity and daytime alertness together.'))),
        ]);
      case 'Activity':
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _sectionHeading('Strain & workouts', 'Understand daily cardiovascular load and review the workouts WHOOP has recorded.'),
          _metric('Daily strain', cycle['strain'], '', 'WHOOP cardiovascular-load estimate on its own strain scale.'),
          _metric('Average heart rate', cycle['averageHeartRate'], ' bpm', 'Average heart rate for the recorded cycle, if supplied.'),
          _metric('Maximum heart rate', cycle['maxHeartRate'], ' bpm', 'Maximum heart rate for the recorded cycle, if supplied.'),
          _WhoopTrendCard(title: 'Daily strain history', records: cycleTrend, valueKey: 'strain', unit: ''),
          const SizedBox(height: 8),
          Text('Recent workouts', style: Theme.of(context).textTheme.titleMedium),
          if (workouts.isEmpty)
            const Card(child: Padding(padding: EdgeInsets.all(16), child: Text('No workout records were returned in the latest sync.')))
          else
            ...workouts.map((workout) {
              final date = DateTime.tryParse('${workout['date'] ?? ''}')?.toLocal();
              final title = '${workout['sport'] ?? 'Workout'}';
              final strain = workout['strain'];
              final duration = workout['durationMinutes'];
              final averageHr = workout['averageHeartRate'];
              final maxHr = workout['maxHeartRate'];
              final details = <String>[
                if (date != null) DateFormat('EEE, d MMM · h:mm a').format(date),
                if (duration != null) '${duration} min',
                if (averageHr != null) 'Avg HR ${averageHr} bpm',
                if (maxHr != null) 'Max HR ${maxHr} bpm',
                if (workout['caloriesKcal'] != null) '${workout['caloriesKcal']} kcal',
                if (workout['distanceKm'] is num && (workout['distanceKm'] as num) > 0) '${(workout['distanceKm'] as num).toStringAsFixed(2)} km',
                if (workout['percentRecorded'] != null) '${workout['percentRecorded']}% recorded',
              ];
              return Card(child: ListTile(
                leading: const CircleAvatar(child: Icon(Icons.directions_run_outlined)),
                title: Text(title),
                subtitle: Text(details.isEmpty ? 'Workout details unavailable' : details.join(' · ')),
                trailing: Text(strain == null ? '—' : 'Strain $strain', style: const TextStyle(fontWeight: FontWeight.w600)),
              ));
            }),
        ]);
      case 'Trends':
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _sectionHeading('Your WHOOP trends', 'Recent records returned by your connected WHOOP account. These are descriptive comparisons, not medical thresholds.'),
          _WhoopTrendCard(title: 'Recovery', records: recoveryTrend, valueKey: 'recovery', unit: '%'),
          _WhoopTrendCard(title: 'HRV', records: recoveryTrend, valueKey: 'hrv', unit: ' ms'),
          _WhoopTrendCard(title: 'Resting heart rate', records: recoveryTrend, valueKey: 'rhr', unit: ' bpm'),
          _WhoopTrendCard(title: 'SpO₂', records: recoveryTrend, valueKey: 'spo2', unit: '%'),
          _WhoopTrendCard(title: 'Sleep performance', records: sleepTrend, valueKey: 'performance', unit: '%'),
          _WhoopTrendCard(title: 'Sleep duration', records: sleepTrend, valueKey: 'durationHours', unit: ' hours'),
          _WhoopTrendCard(title: 'Daily strain', records: cycleTrend, valueKey: 'strain', unit: ''),
        ]);
      default:
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _sectionHeading('Your latest WHOOP snapshot', 'A quick view of recovery, sleep and daily load. Tap a section above for more detail.'),
          _metric('Recovery', recovery['recovery'], '%', 'Daily recovery estimate.'),
          _metric('HRV', recovery['hrv'], ' ms', 'Your personal trend matters more than a single number.'),
          _metric('Resting heart rate', recovery['rhr'], ' bpm', 'Compare with your usual level.'),
          _metric('Blood oxygen (SpO₂)', recovery['spo2'], '%', 'Wearable estimate, when available.'),
          _metric('Sleep performance', sleep['performance'], '%', 'Estimated sleep need achieved.'),
          _metric('Time asleep', sleep['durationHours'], ' hours', 'Total sleep time, not time in bed.'),
          _metric('Sleep efficiency', sleep['efficiency'], '%', 'Wearable estimate of time asleep relative to time in bed.'),
          _metric('Daily strain', cycle['strain'], '', 'Cardiovascular-load estimate.'),
          Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Your connected data', style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Text('${data['counts']?['recovery'] ?? 0} recovery · ${data['counts']?['sleep'] ?? 0} sleep · ${data['counts']?['cycles'] ?? 0} cycle · ${data['counts']?['workouts'] ?? 0} workout records'),
            const SizedBox(height: 6),
            Text('Last sync: ${data['syncedAt'] ?? 'not available'}', style: const TextStyle(fontSize: 12, color: Colors.black54)),
          ]))),
        ]);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!AppConfig.hasSupabase || Supabase.instance.client.auth.currentUser == null) {
      return Scaffold(appBar: AppBar(title: const Text('WHOOP')), body: const Center(child: Text('Sign in to Vitalia to view WHOOP data.')));
    }
    const sections = ['Overview', 'Recovery', 'Sleep', 'Activity', 'Trends'];
    return Scaffold(
      appBar: AppBar(
        title: const Text('WHOOP'),
        actions: [IconButton(onPressed: _refresh, icon: const Icon(Icons.refresh), tooltip: 'Refresh WHOOP data')],
      ),
      body: FutureBuilder<dynamic>(
        future: dashboard,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
          if (snapshot.hasError) return ListView(padding: const EdgeInsets.all(24), children: [
            const Icon(Icons.watch_off_outlined, size: 42),
            const SizedBox(height: 12),
            const Text('WHOOP data is temporarily unavailable.'),
            const SizedBox(height: 8),
            Text('${snapshot.error}', style: const TextStyle(color: Colors.black54)),
            const SizedBox(height: 12),
            OutlinedButton.icon(onPressed: _refresh, icon: const Icon(Icons.refresh), label: const Text('Try again')),
          ]);
          final data = snapshot.data;
          if (data is! Map || data['success'] != true) return ListView(padding: const EdgeInsets.all(24), children: const [
            Text('No authorised WHOOP data is available. Check the WHOOP connection and sync.'),
          ]);
          final safeData = Map<String, dynamic>.from(data);
          return Column(children: [
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(children: sections.map((item) => Padding(
                padding: const EdgeInsets.only(right: 6),
                child: ChoiceChip(label: Text(item), selected: section == item, onSelected: (_) => setState(() => section = item)),
              )).toList()),
            ),
            Expanded(child: RefreshIndicator(
              onRefresh: _refresh,
              child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 28), children: [
                if (workoutImportReport != null) Card(color: const Color(0xFFEAF2EC), child: Padding(padding: const EdgeInsets.all(12), child: Text(workoutImportReport!, style: const TextStyle(fontSize: 12)))),
                _sectionBody(safeData),
                const SizedBox(height: 12),
                const Text('WHOOP metrics are wearable estimates, not medical diagnoses. Interpret changes alongside symptoms and clinical advice.', style: TextStyle(fontSize: 11, color: Colors.black54)),
              ]),
            )),
          ]);
        },
      ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({required this.label, required this.value, required this.detail});
  final String label;
  final String value;
  final String detail;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: const TextStyle(fontSize: 12, color: Colors.black54, fontWeight: FontWeight.w500)),
          const SizedBox(height: 4),
          Text(detail, style: const TextStyle(fontSize: 11, color: Colors.black45, height: 1.35)),
        ])),
        const SizedBox(width: 12),
        Text(value, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700, color: const Color(0xFF345B4B))),
      ]),
    ),
  );
}

class _WhoopTrendCard extends StatelessWidget {
  const _WhoopTrendCard({required this.title, required this.records, required this.valueKey, required this.unit});
  final String title;
  final List<Map<String, dynamic>> records;
  final String valueKey;
  final String unit;

  @override
  Widget build(BuildContext context) {
    final valid = records.where((row) => row[valueKey] is num).toList();
    final values = valid.map((row) => (row[valueKey] as num).toDouble()).toList();
    final latest = values.isEmpty ? null : values.last;
    final previous = values.length < 2 ? null : values[values.length - 2];
    final average = values.isEmpty ? null : values.reduce((a, b) => a + b) / values.length;
    final date = valid.isEmpty ? null : DateTime.tryParse('${valid.last['date'] ?? ''}')?.toLocal();
    return Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
      const SizedBox(height: 8),
      if (values.isEmpty)
        const Text('No history available yet.', style: TextStyle(color: Colors.black54))
      else ...[
        Row(children: [
          Expanded(child: Text('${latest!.toStringAsFixed(1)}$unit', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700))),
          Text('${values.length} records', style: const TextStyle(fontSize: 11, color: Colors.black54)),
        ]),
        Text('Average: ${average!.toStringAsFixed(1)}$unit${previous == null ? '' : ' · Previous: ${previous.toStringAsFixed(1)}$unit'}', style: const TextStyle(fontSize: 12, color: Colors.black54)),
        if (date != null) Text('Latest: ${DateFormat('d MMM yyyy').format(date)}', style: const TextStyle(fontSize: 11, color: Colors.black45)),
        const SizedBox(height: 8),
        SizedBox(height: 44, child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: values.take(14).map((value) {
          final min = values.reduce((a, b) => a < b ? a : b);
          final max = values.reduce((a, b) => a > b ? a : b);
          final range = max - min;
          final height = range == 0 ? 24.0 : 10 + ((value - min) / range) * 32;
          return Expanded(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 2), child: Container(height: height, decoration: BoxDecoration(color: const Color(0xFF648273), borderRadius: BorderRadius.circular(4)))));
        }).toList())),
      ],
    ])));
  }
}

class _HealthOverview extends StatelessWidget {
  const _HealthOverview({required this.entries});
  final List<Map<String, Object?>> entries;

  Map<String, Object?>? _latest(String type) {
    for (final entry in entries) {
      if (entry['type'] == type) return entry;
    }
    return null;
  }

  Map<String, Object?>? _previous(String type, Map<String, Object?>? latest) {
    if (latest == null) return null;
    var foundLatest = false;
    for (final entry in entries) {
      if (entry['type'] != type) continue;
      if (!foundLatest) {
        foundLatest = true;
      } else {
        return entry;
      }
    }
    return null;
  }

  String _date(Map<String, Object?>? entry) {
    if (entry == null) return 'No reading yet';
    final date = DateTime.parse(entry['recorded_at'] as String).toLocal();
    return DateFormat('d MMM').format(date);
  }

  String _signedDelta(Object? current, Object? previous) {
    final now = num.tryParse('${current ?? ''}');
    final before = num.tryParse('${previous ?? ''}');
    if (now == null || before == null) return '—';
    final delta = now - before;
    return '${delta > 0 ? '+' : ''}${delta.toStringAsFixed(0)}';
  }

  String _change(num? current, num? previous, String unit) {
    if (current == null || previous == null) return 'No previous reading';
    final delta = current - previous;
    final sign = delta > 0 ? '+' : '';
    return ' $sign${delta.toStringAsFixed(1)} $unit vs previous';
  }

  @override
  Widget build(BuildContext context) {
    final glucose = _latest('glucose');
    final glucosePrev = _previous('glucose', glucose);
    final bp = _latest('blood_pressure');
    final bpPrev = _previous('blood_pressure', bp);
    final weight = _latest('weight');
    final weightPrev = _previous('weight', weight);
    final hasAny = glucose != null || bp != null || weight != null;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('YOUR LATEST READINGS', style: TextStyle(fontSize: 11, letterSpacing: 1.4, fontWeight: FontWeight.bold, color: Color(0xFF648273))),
          const SizedBox(height: 12),
          if (!hasAny)
            const Text('Your glucose, blood pressure and weight readings will appear here as you log them.', style: TextStyle(color: Colors.black54, height: 1.4))
          else ...[
            if (glucose != null)
              _OverviewLine(
                icon: Icons.bloodtype_outlined, label: 'Glucose',
                value: '${glucose['glucose_mg_dl']} mg/dL',
                detail: '${_date(glucose)} · ${_change(num.tryParse('${glucose['glucose_mg_dl'] ?? ''}'), num.tryParse('${glucosePrev?['glucose_mg_dl'] ?? ''}'), 'mg/dL')}',
              ),
            if (bp != null) ...[
              if (glucose != null) const Divider(height: 20),
              _OverviewLine(
                icon: Icons.favorite_border, label: 'Blood pressure',
                value: '${bp['systolic_mmhg']}/${bp['diastolic_mmhg']} mmHg',
                detail: '${_date(bp)}${bpPrev == null ? '' : ' · systolic ${_signedDelta(bp['systolic_mmhg'], bpPrev['systolic_mmhg'])} · diastolic ${_signedDelta(bp['diastolic_mmhg'], bpPrev['diastolic_mmhg'])} mmHg vs previous'}',
              ),
            ],
            if (weight != null) ...[
              if (glucose != null || bp != null) const Divider(height: 20),
              _OverviewLine(
                icon: Icons.monitor_weight_outlined, label: 'Weight',
                value: '${weight['weight_kg']} kg',
                detail: '${_date(weight)} · ${_change(num.tryParse('${weight['weight_kg'] ?? ''}'), num.tryParse('${weightPrev?['weight_kg'] ?? ''}'), 'kg')}',
              ),
            ],
          ],
          const SizedBox(height: 8),
          const Text('Comparisons are against your previous logged reading, not a medical assessment.', style: TextStyle(fontSize: 11, color: Colors.black45)),
        ]),
      ),
    );
  }
}

class _HealthTrends extends StatefulWidget {
  const _HealthTrends({required this.entries});
  final List<Map<String, Object?>> entries;

  @override
  State<_HealthTrends> createState() => _HealthTrendsState();
}

class _HealthTrendsState extends State<_HealthTrends> {
  String metric = 'glucose';
  int days = 30;

  @override
  Widget build(BuildContext context) {
    final key = metric == 'glucose' ? 'glucose_mg_dl' : metric == 'weight' ? 'weight_kg' : 'systolic_mmhg';
    final points = widget.entries.where((entry) {
      if (entry['type'] != (metric == 'blood_pressure' ? 'blood_pressure' : metric)) return false;
      final date = DateTime.tryParse(entry['recorded_at'] as String? ?? '');
      return date != null && date.isAfter(DateTime.now().subtract(Duration(days: days)));
    }).toList().reversed.toList();
    final values = points.map((entry) => num.tryParse('${entry[key] ?? ''}')?.toDouble())
        .whereType<double>().toList();
    final diastolicValues = points.map((entry) => num.tryParse('${entry['diastolic_mmhg'] ?? ''}')?.toDouble()).whereType<double>().toList();
    final unit = metric == 'glucose' ? 'mg/dL' : metric == 'weight' ? 'kg' : 'mmHg';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('YOUR TRENDS', style: TextStyle(fontSize: 11, letterSpacing: 1.4, fontWeight: FontWeight.bold, color: Color(0xFF648273))),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'glucose', label: Text('Glucose')),
                ButtonSegment(value: 'weight', label: Text('Weight')),
                ButtonSegment(value: 'blood_pressure', label: Text('BP')),
              ],
              selected: {metric},
              onSelectionChanged: (selection) => setState(() => metric = selection.first),
              showSelectedIcon: false,
            )),
          ]),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerRight,
            child: DropdownButton<int>(
              value: days,
              underline: const SizedBox.shrink(),
              items: const [
                DropdownMenuItem(value: 7, child: Text('Last 7 days')),
                DropdownMenuItem(value: 30, child: Text('Last 30 days')),
                DropdownMenuItem(value: 90, child: Text('Last 90 days')),
              ],
              onChanged: (value) { if (value != null) setState(() => days = value); },
            ),
          ),
          if (values.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Text('Log a few ${metric == 'glucose' ? 'glucose readings' : metric == 'weight' ? 'weight readings' : 'blood pressure readings'} to see your trend here.', style: const TextStyle(color: Colors.black54)),
            )
          else ...[
            SizedBox(
              height: 150,
              width: double.infinity,
              child: CustomPaint(
                painter: _TrendPainter(values: values, secondValues: metric == 'blood_pressure' ? diastolicValues : null),
                child: const SizedBox.expand(),
              ),
            ),
            if (metric == 'blood_pressure') ...[
              const SizedBox(height: 4),
              Row(children: [
                Container(width: 9, height: 9, decoration: const BoxDecoration(color: Color(0xFF648273), shape: BoxShape.circle)),
                const SizedBox(width: 5),
                const Text('Systolic', style: TextStyle(fontSize: 11, color: Colors.black54)),
                const SizedBox(width: 16),
                Container(width: 9, height: 9, decoration: const BoxDecoration(color: Color(0xFFB18A55), shape: BoxShape.circle)),
                const SizedBox(width: 5),
                const Text('Diastolic', style: TextStyle(fontSize: 11, color: Colors.black54)),
              ]),
            ],
            const SizedBox(height: 8),
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              Text('${values.length} readings', style: const TextStyle(fontSize: 11, color: Colors.black54)),
              Text(metric == 'blood_pressure' ? 'Latest: ${values.last.toStringAsFixed(0)}/${diastolicValues.isEmpty ? '—' : diastolicValues.last.toStringAsFixed(0)} $unit' : 'Latest: ${values.last.toStringAsFixed(1)} $unit', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
            ]),
            const SizedBox(height: 6),
            const Text('A visual record of your measurements, not a diagnosis or target range.', style: TextStyle(fontSize: 11, color: Colors.black45)),
          ],
        ]),
      ),
    );
  }
}

class _TrendPainter extends CustomPainter {
  _TrendPainter({required this.values, this.secondValues});
  final List<double> values;
  final List<double>? secondValues;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.isEmpty || size.isEmpty) return;
    const left = 8.0;
    const right = 8.0;
    const top = 12.0;
    const bottom = 12.0;
    final chart = Rect.fromLTRB(left, top, size.width - right, size.height - bottom);
    final gridPaint = Paint()..color = const Color(0xFFE8EBE5)..strokeWidth = 1;
    for (var i = 0; i < 4; i++) {
      final y = chart.top + chart.height * i / 3;
      canvas.drawLine(Offset(chart.left, y), Offset(chart.right, y), gridPaint);
    }
    final allValues = [...values, ...?secondValues];
    final minValue = allValues.reduce((a, b) => a < b ? a : b);
    final maxValue = allValues.reduce((a, b) => a > b ? a : b);
    final spread = maxValue - minValue;
    final padding = spread == 0 ? (maxValue.abs() * 0.05).clamp(1.0, 10.0).toDouble() : spread * 0.18;
    final low = minValue - padding;
    final high = maxValue + padding;
    final points = <Offset>[];
    for (var i = 0; i < values.length; i++) {
      final x = values.length == 1 ? chart.center.dx : chart.left + chart.width * i / (values.length - 1);
      final y = chart.bottom - ((values[i] - low) / (high - low)) * chart.height;
      points.add(Offset(x, y));
    }
    final line = Paint()..color = const Color(0xFF648273)..strokeWidth = 2.5..style = PaintingStyle.stroke..strokeCap = StrokeCap.round;
    if (points.length > 1) {
      final path = Path()..moveTo(points.first.dx, points.first.dy);
      for (var i = 1; i < points.length; i++) { path.lineTo(points[i].dx, points[i].dy); }
      canvas.drawPath(path, line);
    }
    final dot = Paint()..color = const Color(0xFF547665);
    for (final point in points) { canvas.drawCircle(point, 3.5, dot); }
    final secondary = secondValues;
    if (secondary != null && secondary.isNotEmpty) {
      final secondPoints = <Offset>[];
      for (var i = 0; i < secondary.length; i++) {
        final x = secondary.length == 1 ? chart.center.dx : chart.left + chart.width * i / (secondary.length - 1);
        final y = chart.bottom - ((secondary[i] - low) / (high - low)) * chart.height;
        secondPoints.add(Offset(x, y));
      }
      final secondLine = Paint()..color = const Color(0xFFB18A55)..strokeWidth = 2.5..style = PaintingStyle.stroke..strokeCap = StrokeCap.round;
      if (secondPoints.length > 1) {
        final path = Path()..moveTo(secondPoints.first.dx, secondPoints.first.dy);
        for (var i = 1; i < secondPoints.length; i++) { path.lineTo(secondPoints[i].dx, secondPoints[i].dy); }
        canvas.drawPath(path, secondLine);
      }
      final secondDot = Paint()..color = const Color(0xFFB18A55);
      for (final point in secondPoints) { canvas.drawCircle(point, 3.5, secondDot); }
    }
  }

  @override
  bool shouldRepaint(covariant _TrendPainter oldDelegate) =>
      oldDelegate.values.length != values.length ||
      oldDelegate.values.asMap().entries.any((entry) => entry.value != values[entry.key]) ||
      oldDelegate.secondValues?.join(',') != secondValues?.join(',');
}

class _OverviewLine extends StatelessWidget {
  const _OverviewLine({required this.icon, required this.label, required this.value, required this.detail});
  final IconData icon;
  final String label;
  final String value;
  final String detail;
  @override
  Widget build(BuildContext context) => Row(children: [
    CircleAvatar(radius: 18, backgroundColor: const Color(0xFFEEF2EC), child: Icon(icon, size: 19, color: const Color(0xFF547665))),
    const SizedBox(width: 10),
    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label, style: const TextStyle(fontSize: 12, color: Colors.black54)),
      Text(detail, style: const TextStyle(fontSize: 11, color: Colors.black45), maxLines: 2, overflow: TextOverflow.ellipsis),
    ])),
    const SizedBox(width: 8),
    Text(value, style: const TextStyle(fontWeight: FontWeight.w700)),
  ]);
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
      'exercise' => (entry['detail'] as String?)?.isNotEmpty == true ? entry['detail'] as String : 'Activity',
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
    final subtitleParts = <String>[DateFormat('d MMM, h:mm a').format(time)];
    if (entry['source'] == 'whoop') subtitleParts.add('WHOOP detected');
    final note = (entry['notes'] as String?)?.trim();
    if (note != null && note.isNotEmpty) subtitleParts.add(note);
    return Card(child: ListTile(
      leading: CircleAvatar(backgroundColor: const Color(0xFFEEF2EC), child: Icon(type == 'glucose' ? Icons.bloodtype_outlined : type == 'blood_pressure' ? Icons.favorite_border : type == 'weight' ? Icons.monitor_weight_outlined : type == 'meal' ? Icons.restaurant_outlined : type == 'symptom' || type == 'note' ? Icons.note_alt_outlined : type == 'lab_result' ? Icons.biotech_outlined : Icons.directions_walk_outlined, color: const Color(0xFF547665))),
      title: Text(title), subtitle: Text(subtitleParts.join(' · '), maxLines: 2, overflow: TextOverflow.ellipsis),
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
  final quantity = TextEditingController();
  final metricName = TextEditingController();
  final metricValue = TextEditingController();
  final metricUnit = TextEditingController();
  final intensity = TextEditingController();
  final distance = TextEditingController();
  String quantityUnit = 'g';
  String meal = 'Breakfast';
  String timing = 'Fasting';
  String interval = '120';
  DateTime recordedAt = DateTime.now();
  bool saving = false;

  bool get isGlucose => widget.type == 'glucose';
  bool get isWeight => widget.type == 'weight';
  bool get isMeal => widget.type == 'meal';
  bool get isExercise => widget.type == 'exercise';
  bool get isSymptom => widget.type == 'symptom';
  bool get isLabResult => widget.type == 'lab_result';
  bool get isVitalMetric => widget.type == 'vital_metric';
  bool get isNote => widget.type == 'note';

  @override
  void dispose() {
    glucose.dispose(); systolic.dispose(); diastolic.dispose(); pulse.dispose(); weight.dispose(); notes.dispose(); detail.dispose(); duration.dispose();
    labTestName.dispose(); labValue.dispose(); labUnit.dispose(); labRange.dispose(); labStatus.dispose();
    quantity.dispose(); metricName.dispose(); metricValue.dispose(); metricUnit.dispose(); intensity.dispose(); distance.dispose();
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

  Future<void> chooseRecordedAt() async {
    final date = await showDatePicker(
      context: context,
      initialDate: recordedAt,
      firstDate: DateTime(2000),
      lastDate: DateTime.now().add(const Duration(days: 1)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(recordedAt),
    );
    if (time == null || !mounted) return;
    setState(() {
      recordedAt = DateTime(date.year, date.month, date.day, time.hour, time.minute);
    });
  }

  Future<void> save() async {
    if (!formKey.currentState!.validate()) return;
    setState(() => saving = true);
    final capturedAt = recordedAt.toUtc();
    if (isGlucose) {
      await HealthStore.instance.addGlucose(
        value: double.parse(glucose.text), timing: timing,
        meal: (timing == 'Before meal' || timing == 'After meal') ? meal : null,
        minutesAfterMeal: timing == 'After meal' ? int.parse(interval) : null,
        notes: notes.text.trim(), recordedAt: capturedAt,
      );
    } else if (isWeight) {
      await HealthStore.instance.addWeight(value: double.parse(weight.text), notes: notes.text.trim(), recordedAt: capturedAt);
    } else if (isMeal) {
      await HealthStore.instance.addMeal(detail: detail.text.trim(), quantity: double.parse(quantity.text), quantityUnit: quantityUnit, meal: meal, notes: notes.text.trim(), recordedAt: capturedAt);
    } else if (isExercise) {
      await HealthStore.instance.addExercise(detail: detail.text.trim(), durationMinutes: int.parse(duration.text), intensity: intensity.text.trim(), distanceKm: double.tryParse(distance.text), notes: notes.text.trim(), recordedAt: capturedAt);
    } else if (isSymptom) {
      await HealthStore.instance.addSymptom(detail: detail.text.trim(), notes: notes.text.trim(), recordedAt: capturedAt);
    } else if (isNote) {
      await HealthStore.instance.addNote(detail: detail.text.trim(), notes: notes.text.trim(), recordedAt: capturedAt);
    } else if (isVitalMetric) {
      await HealthStore.instance.addVitalMetric(name: metricName.text.trim(), value: double.parse(metricValue.text), unit: metricUnit.text.trim(), notes: notes.text.trim(), recordedAt: capturedAt);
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
          Text(isGlucose ? 'Add glucose reading' : isWeight ? 'Add weight' : isMeal ? 'Log a meal' : isExercise ? 'Log activity' : isSymptom ? 'Record a symptom' : isLabResult ? 'Add lab result' : isVitalMetric ? 'Add health metric' : isNote ? 'Add health note' : 'Add blood pressure', style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 6),
          OutlinedButton.icon(
            onPressed: chooseRecordedAt,
            icon: const Icon(Icons.calendar_month_outlined),
            label: Text('Date & time: ${DateFormat('d MMM yyyy, h:mm a').format(recordedAt)}'),
          ),
          const Text('Defaults to now. Change this if you are entering an earlier reading or event.', style: TextStyle(color: Colors.black54, fontSize: 12)),
          const SizedBox(height: 18),
          if (isMeal) ...[
            _field('Food / drink item', detail, validator: (v) => (v == null || v.trim().isEmpty) ? 'Enter the food or drink' : null),
            const SizedBox(height: 12),
            _field('Quantity', quantity, validator: positiveNumber, decimal: true),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(value: quantityUnit, decoration: const InputDecoration(labelText: 'Unit'), items: ['g','ml','piece','serving','cup','tbsp','tsp'].map((x) => DropdownMenuItem(value: x, child: Text(x))).toList(), onChanged: (v) => setState(() => quantityUnit = v ?? 'g')),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(value: meal, decoration: const InputDecoration(labelText: 'Meal'), items: ['Breakfast','Mid-morning','Lunch','Evening snack','Dinner','Other'].map((x) => DropdownMenuItem(value: x, child: Text(x))).toList(), onChanged: (v) => setState(() => meal = v ?? 'Other')),
          ] else if (isSymptom || isNote) ...[
            _field(isSymptom ? 'What are you experiencing?' : 'Note', detail, validator: (v) => (v == null || v.trim().isEmpty) ? 'Please add a description' : null),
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
            const SizedBox(height: 12),
            _field('Intensity (optional: easy, moderate, hard)', intensity),
            const SizedBox(height: 12),
            _field('Distance in km (optional)', distance, validator: (v) => positiveNumber(v, optional: true), decimal: true),
           ] else if (isVitalMetric) ...[
            _field('Metric (e.g. temperature, oxygen saturation, pulse)', metricName, validator: (v) => (v == null || v.trim().isEmpty) ? 'Enter the metric name' : null),
            const SizedBox(height: 12),
            _field('Value', metricValue, validator: positiveNumber, decimal: true),
            const SizedBox(height: 12),
            _field('Unit (e.g. °C, %, bpm)', metricUnit, validator: (v) => (v == null || v.trim().isEmpty) ? 'Enter the unit' : null),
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
          SizedBox(width: double.infinity, child: FilledButton(onPressed: saving ? null : save, child: Text(saving ? 'Saving…' : (isMeal || isExercise || isSymptom || isNote || isLabResult || isVitalMetric) ? 'Save entry' : 'Save reading'))),
        ]),
      )),
    );
  }

  Widget _field(String label, TextEditingController controller, {String? Function(String?)? validator, bool decimal = false}) =>
    TextFormField(controller: controller, keyboardType: TextInputType.numberWithOptions(decimal: decimal), validator: validator, decoration: InputDecoration(labelText: label));
}
