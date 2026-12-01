import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/models/health_status.dart';
import '../../core/models/rail_models.dart';
import '../../core/services/rail_api.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _api = RailApi();
  final _fromController = TextEditingController();
  final _toController = TextEditingController();
  final _planLabelController = TextEditingController();
  DateTime _date = DateTime.now();
  Station? _from;
  Station? _to;
  int _tab = 0;
  bool _loading = true;
  bool _searching = false;
  bool _signedIn = false;
  String? _error;
  String? _notice;
  String _username = '';
  List<Station> _fromOptions = [];
  List<Station> _toOptions = [];
  List<TrainMatch> _results = [];
  List<SavedJourney> _saved = [];
  List<BookingPlan> _plans = [];
  List<NotificationLog> _notifications = [];
  HealthStatus? _health;

  @override
  void initState() {
    super.initState();
    _initialize();
  }

  Future<void> _initialize() async {
    try {
      await _api.restoreSession();
      _signedIn = _api.isSignedIn;
      final healthJson = await _api.health();
      _health = HealthStatus.fromJson(healthJson);
      if (_signedIn) await _loadAccount();
    } catch (_) {
      _health = null;
      _signedIn = _api.isSignedIn;
      if (_signedIn) await _loadAccount();
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _loadAccount() async {
    try {
      final profile = await _api.request('GET', '/auth/profile/') as Map<String, dynamic>;
      _username = profile['username'] as String? ?? '';
      _saved = await _api.savedJourneys();
      _plans = await _api.bookingPlans();
      _notifications = await _api.notifications();
    } catch (error) {
      _error = _message(error);
    }
  }

  @override
  void dispose() {
    _api.close();
    _fromController.dispose();
    _toController.dispose();
    _planLabelController.dispose();
    super.dispose();
  }

  String get _dateText => '${_date.year.toString().padLeft(4, '0')}-${_date.month.toString().padLeft(2, '0')}-${_date.day.toString().padLeft(2, '0')}';

  String _message(Object error) => error.toString().replaceFirst('Exception: ', '');

  Future<void> _suggest(String query, bool source) async {
    if (query.trim().length < 2) {
      setState(() => source ? _fromOptions = [] : _toOptions = []);
      return;
    }
    try {
      final options = await _api.searchStations(query.trim());
      if (!mounted) return;
      setState(() => source ? _fromOptions = options : _toOptions = options);
    } catch (_) {
      if (mounted) setState(() => source ? _fromOptions = [] : _toOptions = []);
    }
  }

  Future<void> _search() async {
    FocusScope.of(context).unfocus();
    if (_from == null || _to == null) {
      setState(() => _error = 'Choose both stations from the suggestions.');
      return;
    }
    if (_from!.code == _to!.code) {
      setState(() => _error = 'Choose a different destination station.');
      return;
    }
    setState(() { _searching = true; _error = null; _notice = 'Sample timetable data for development; not live railway information.'; });
    try {
      final found = await _api.searchTrains(_from!.code, _to!.code, _dateText);
      if (mounted) setState(() => _results = found);
    } catch (error) {
      if (mounted) setState(() { _results = []; _error = _message(error); });
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  Future<void> _saveRoute() async {
    if (!_signedIn) { await _showAuth(); return; }
    if (_from == null || _to == null) return;
    try {
      await _api.saveJourney(_from!.code, _to!.code, _dateText);
      await _refreshSaved();
      if (mounted) _snack('${_from!.code} to ${_to!.code} saved.');
    } catch (error) {
      if (mounted) _snack(_message(error));
    }
  }

  Future<void> _refreshSaved() async {
    if (!_signedIn) return;
    try {
      final journeys = await _api.savedJourneys();
      if (mounted) setState(() => _saved = journeys);
    } catch (error) {
      if (mounted) _snack(_message(error));
    }
  }

  Future<void> _showAuth() async {
    final result = await showDialog<_AuthResult>(context: context, builder: (_) => const _AuthDialog());
    if (result == null) return;
    try {
      if (result.register) {
        await _api.register(result.username, result.email, result.password);
      } else {
        await _api.signIn(result.email, result.password);
      }
      await _loadAccount();
      if (mounted) setState(() { _signedIn = true; _error = null; });
    } catch (error) {
      if (mounted) _snack(_message(error));
    }
  }

  Future<void> _signOut() async {
    await _api.signOut();
    if (mounted) setState(() { _signedIn = false; _username = ''; _saved = []; });
  }

  void _snack(String text) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Row(children: [
          _BrandMark(), SizedBox(width: 10), Text('railswift', style: TextStyle(fontWeight: FontWeight.w800, letterSpacing: -.4)),
        ]),
        actions: [
          if (_signedIn)
            PopupMenuButton<String>(
              tooltip: 'Account',
              onSelected: (value) { if (value == 'signout') _signOut(); },
              itemBuilder: (_) => [PopupMenuItem(value: 'signout', child: Text('Sign out · $_username'))],
              child: Padding(padding: const EdgeInsets.symmetric(horizontal: 18), child: CircleAvatar(radius: 17, child: Text(_username.isEmpty ? 'K' : _username[0].toUpperCase())),),
            )
          else
            TextButton(onPressed: _showAuth, child: const Text('Sign in')),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : IndexedStack(index: _tab, children: [_searchPage(), _savedPage(), _plannerPage()]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (value) { setState(() => _tab = value); if (value == 1) _refreshSaved(); if (value == 2) _refreshPlanner(); },
        destinations: const [
          NavigationDestination(icon: Icon(Icons.search), label: 'Find a train'),
          NavigationDestination(icon: Icon(Icons.bookmark_outline), label: 'Saved journeys'),
          NavigationDestination(icon: Icon(Icons.notifications_active_outlined), label: 'Plan & remind'),
        ],
      ),
    );
  }

  Widget _searchPage() => ListView(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 30),
        children: [
          Text('YOUR JOURNEY, THOUGHTFULLY PLANNED', style: TextStyle(color: Theme.of(context).colorScheme.primary, fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 1.2)),
          const SizedBox(height: 12),
          Text('A little more certainty\nfor the journey ahead.', style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w700, height: 1.15, letterSpacing: -.8)),
          const SizedBox(height: 8),
          Text('Find a train and keep your favourite routes close.', style: TextStyle(color: Colors.blueGrey.shade600, height: 1.5)),
          const SizedBox(height: 24),
          _stationField('From', _fromController, _from, _fromOptions, true),
          const SizedBox(height: 12),
          _stationField('To', _toController, _to, _toOptions, false),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () async {
              final picked = await showDatePicker(context: context, initialDate: _date, firstDate: DateTime.now(), lastDate: DateTime.now().add(const Duration(days: 365)));
              if (picked != null) setState(() => _date = picked);
            },
            icon: const Icon(Icons.calendar_month_outlined),
            label: Align(alignment: Alignment.centerLeft, child: Text('Journey date  ·  $_dateText')),
            style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16), alignment: Alignment.centerLeft),
          ),
          const SizedBox(height: 14),
          FilledButton.icon(onPressed: _searching ? null : _search, icon: const Icon(Icons.search), label: Text(_searching ? 'Searching…' : 'Search trains'), style: FilledButton.styleFrom(padding: const EdgeInsets.all(15))),
          if (_error != null) ...[const SizedBox(height: 10), Text(_error!, style: const TextStyle(color: Colors.red), key: const Key('search-error'))],
          if (_health != null) ...[const SizedBox(height: 16), _connectionBanner()],
          if (_notice != null) ...[
            const SizedBox(height: 24),
            Text('${_results.length} ${_results.length == 1 ? 'train' : 'trains'}', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Text(_notice!, style: TextStyle(color: Colors.blueGrey.shade600, fontSize: 12)),
            const SizedBox(height: 10),
            if (_results.isEmpty && !_searching) const _EmptyCard(message: 'No sample trains found for this route yet.'),
            ..._results.map(_trainCard),
          ],
          const SizedBox(height: 22),
          Text('Schedules shown here are sample data. Booking is completed by you on the official railway platform.', style: TextStyle(color: Colors.blueGrey.shade500, fontSize: 11, height: 1.45)),
        ],
      );

  Widget _stationField(String label, TextEditingController controller, Station? selected, List<Station> options, bool source) {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      TextField(
        controller: controller,
        onChanged: (value) {
          if (source) {
            _from = null;
          } else {
            _to = null;
          }
          _suggest(value, source);
        },
        decoration: InputDecoration(labelText: label, hintText: 'City or station', prefixIcon: Icon(source ? Icons.trip_origin : Icons.place_outlined), suffixIcon: selected == null ? null : const Icon(Icons.check_circle, color: Colors.green)),
      ),
      if (options.isNotEmpty && selected == null)
        Card(margin: EdgeInsets.zero, child: Column(children: options.map((station) => ListTile(
          dense: true,
          title: Text(station.name),
          subtitle: Text('${station.city} · ${station.code}'),
          onTap: () => setState(() {
            if (source) { _from = station; _fromController.text = '${station.name} (${station.code})'; _fromOptions = []; }
            else { _to = station; _toController.text = '${station.name} (${station.code})'; _toOptions = []; }
          }),
        )).toList())),
    ]);
  }

  Widget _trainCard(TrainMatch train) {
    final alreadySaved = _saved.any((item) => item.source.code == train.fromCode && item.destination.code == train.toCode && item.date == _dateText);
    final duration = train.durationMinutes == null ? '—' : '${train.durationMinutes! ~/ 60}h ${(train.durationMinutes! % 60).toString().padLeft(2, '0')}m';
    return Card(
      margin: const EdgeInsets.only(top: 10),
      color: Colors.white,
      child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [const Icon(Icons.train, color: Color(0xFF246D53)), const SizedBox(width: 10), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(train.name, style: const TextStyle(fontWeight: FontWeight.w700)), Text('${train.number} · ${train.isDemo ? 'Demo timetable' : 'Schedule'}', style: TextStyle(color: Colors.blueGrey.shade600, fontSize: 12))])), const Chip(label: Text('SAMPLE DATA', style: TextStyle(fontSize: 9))) ]),
        const SizedBox(height: 18),
        Row(children: [Expanded(child: _timeCell(train.departure ?? '—', train.fromCode, false)), Column(children: [Text(duration, style: TextStyle(color: Colors.blueGrey.shade600, fontSize: 11)), const SizedBox(width: 70, child: Divider())]), Expanded(child: _timeCell(train.arrival ?? '—', train.toCode, true))]),
        const SizedBox(height: 12),
        Row(children: [Expanded(child: Text('${train.fromName}  →  ${train.toName}', style: TextStyle(color: Colors.blueGrey.shade600, fontSize: 12))), TextButton.icon(onPressed: _saveRoute, icon: Icon(alreadySaved ? Icons.check : Icons.bookmark_add_outlined, size: 17), label: Text(alreadySaved ? 'Saved' : 'Save route'))]),
      ])),
    );
  }

  Widget _timeCell(String time, String code, bool right) => Column(crossAxisAlignment: right ? CrossAxisAlignment.end : CrossAxisAlignment.start, children: [Text(time, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)), Text(code, style: TextStyle(color: Colors.blueGrey.shade600, fontSize: 12))]);

  Widget _connectionBanner() {
    final connected = _health?.status == 'ok';
    return Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: connected ? const Color(0xFFEAF4EC) : const Color(0xFFFFF4E3), borderRadius: BorderRadius.circular(14)), child: Row(children: [Icon(connected ? Icons.check_circle_outline : Icons.info_outline, color: connected ? Colors.green.shade700 : Colors.orange.shade800, size: 19), const SizedBox(width: 8), Expanded(child: Text(connected ? 'RailSwift API and database are ready.' : 'API is reachable; database status needs attention.', style: const TextStyle(fontSize: 12)))]));
  }

  Widget _savedPage() {
    if (!_signedIn) return Center(child: Padding(padding: const EdgeInsets.all(28), child: Column(mainAxisSize: MainAxisSize.min, children: [const Icon(Icons.bookmark_border, size: 42, color: Color(0xFF246D53)), const SizedBox(height: 12), Text('Your journeys, all in one place', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)), const SizedBox(height: 6), Text('Sign in to save a route and find it again when you need it.', textAlign: TextAlign.center, style: TextStyle(color: Colors.blueGrey.shade600)), const SizedBox(height: 18), FilledButton(onPressed: _showAuth, child: const Text('Sign in to save'))])));
    if (_saved.isEmpty) return const _EmptyCard(message: 'No saved journeys yet. Search for a route and save it for next time.');
    return RefreshIndicator(onRefresh: _refreshSaved, child: ListView(padding: const EdgeInsets.all(16), children: [Text('Saved journeys', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700)), const SizedBox(height: 14), ..._saved.map((journey) => Card(child: ListTile(leading: const CircleAvatar(child: Icon(Icons.route)), title: Text(journey.label.isEmpty ? '${journey.source.city} to ${journey.destination.city}' : journey.label), subtitle: Text('${journey.source.code} → ${journey.destination.code}${journey.date == null ? ' · Favourite route' : ' · ${journey.date}'}'), trailing: IconButton(tooltip: 'Remove saved journey', icon: const Icon(Icons.close), onPressed: () async { try { await _api.deleteJourney(journey.id); setState(() => _saved.removeWhere((item) => item.id == journey.id)); } catch (error) { _snack(_message(error)); } })))),]));
  }

  Future<void> _refreshPlanner() async {
    if (!_signedIn) return;
    try {
      final plans = await _api.bookingPlans();
      final notifications = await _api.notifications();
      if (mounted) setState(() { _plans = plans; _notifications = notifications; });
    } catch (error) { if (mounted) _snack(_message(error)); }
  }

  Future<void> _createPlan() async {
    if (!_signedIn) { await _showAuth(); return; }
    if (_from == null || _to == null) { _snack('Choose your route in Find a train first.'); return; }
    try {
      final plan = await _api.createBookingPlan(source: _from!.code, destination: _to!.code, date: _dateText, travelClass: 'SL', quota: 'GN', label: _planLabelController.text.trim());
      if (mounted) setState(() { _plans = [..._plans, plan]; _planLabelController.clear(); });
      if (mounted) _snack('Booking plan created.');
    } catch (error) { if (mounted) _snack(_message(error)); }
  }

  Future<void> _scheduleReminder(BookingPlan plan) async {
    final date = await showDatePicker(context: context, initialDate: DateTime.now().add(const Duration(days: 1)), firstDate: DateTime.now(), lastDate: DateTime.now().add(const Duration(days: 365)));
    if (date == null || !mounted) return;
    final time = await showTimePicker(context: context, initialTime: const TimeOfDay(hour: 8, minute: 0));
    if (time == null || !mounted) return;
    try {
      final reminder = await _api.createBookingReminder(plan.id, DateTime(date.year, date.month, date.day, time.hour, time.minute));
      if (mounted) setState(() { _plans = _plans.map((item) => item.id == plan.id ? BookingPlan(id: item.id, label: item.label, source: item.source, destination: item.destination, date: item.date, travelClass: item.travelClass, quota: item.quota, status: item.status, reminders: [...item.reminders, reminder], handoffUrl: item.handoffUrl) : item).toList(); });
      if (mounted) _snack('Email reminder scheduled.');
    } catch (error) { if (mounted) _snack(_message(error)); }
  }

  Future<void> _changePlanStatus(BookingPlan plan, String status) async {
    try {
      final updated = await _api.updateBookingPlan(plan.id, status);
      if (mounted) setState(() => _plans = _plans.map((item) => item.id == plan.id ? updated : item).toList());
    } catch (error) { if (mounted) _snack(_message(error)); }
  }

  Future<void> _removePlan(BookingPlan plan) async {
    try {
      await _api.deleteBookingPlan(plan.id);
      if (mounted) setState(() => _plans = _plans.where((item) => item.id != plan.id).toList());
    } catch (error) { if (mounted) _snack(_message(error)); }
  }

  Widget _plannerPage() {
    if (!_signedIn) return Center(child: Padding(padding: const EdgeInsets.all(28), child: Column(mainAxisSize: MainAxisSize.min, children: [const Icon(Icons.notifications_active_outlined, size: 42, color: Color(0xFF246D53)), const SizedBox(height: 12), Text('Plan your booking day', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)), const SizedBox(height: 6), Text('Create a booking plan and schedule email reminders for your journey.', textAlign: TextAlign.center, style: TextStyle(color: Colors.blueGrey.shade600)), const SizedBox(height: 18), FilledButton(onPressed: _showAuth, child: const Text('Sign in to plan'))])));
    return RefreshIndicator(onRefresh: _refreshPlanner, child: ListView(padding: const EdgeInsets.all(16), children: [
      Text('Booking plans & reminders', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
      const SizedBox(height: 6), Text(_from != null && _to != null ? '${_from!.code} → ${_to!.code} · $_dateText' : 'Choose a route in Find a train, then save your plan here.', style: TextStyle(color: Colors.blueGrey.shade600)),
      const SizedBox(height: 14), TextField(controller: _planLabelController, maxLength: 80, decoration: const InputDecoration(labelText: 'Plan name (optional)', hintText: 'Weekend visit')),
      FilledButton.icon(onPressed: _from != null && _to != null ? _createPlan : null, icon: const Icon(Icons.add), label: const Text('Create booking plan')),
      const SizedBox(height: 18),
      if (_plans.isEmpty) const _EmptyCard(message: 'No booking plans yet. Create one after choosing a route.'),
      ..._plans.map((plan) => Card(margin: const EdgeInsets.only(bottom: 12), child: Padding(padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [const Icon(Icons.train, color: Color(0xFF246D53)), const SizedBox(width: 9), Expanded(child: Text(plan.label.isEmpty ? '${plan.source.city} to ${plan.destination.city}' : plan.label, style: const TextStyle(fontWeight: FontWeight.w700))), Chip(label: Text(plan.status.toUpperCase()))]),
        Text('${plan.source.code} → ${plan.destination.code} · ${plan.date} · ${plan.travelClass} / ${plan.quota}', style: TextStyle(color: Colors.blueGrey.shade600, fontSize: 12)),
        if (plan.reminders.isNotEmpty) ...[const SizedBox(height: 8), ...plan.reminders.map((reminder) => Text('Reminder · ${reminder.remindAt.toLocal()} · ${reminder.status}', style: TextStyle(color: Colors.blueGrey.shade600, fontSize: 12)))],
        Wrap(spacing: 4, children: [TextButton.icon(onPressed: () async { final uri = Uri.parse(plan.handoffUrl); if (!await launchUrl(uri, mode: LaunchMode.externalApplication) && mounted) _snack('Could not open the official booking site.'); }, icon: const Icon(Icons.open_in_new, size: 16), label: const Text('Official booking site')), if (plan.status == 'planned') TextButton(onPressed: () => _scheduleReminder(plan), child: const Text('Add reminder')), if (plan.status == 'planned') TextButton(onPressed: () => _changePlanStatus(plan, 'booked'), child: const Text('Mark booked')), if (plan.status == 'planned') TextButton(onPressed: () => _changePlanStatus(plan, 'cancelled'), child: const Text('Cancel')), if (plan.status == 'cancelled') TextButton(onPressed: () => _removePlan(plan), child: const Text('Delete plan'))]),
      ])))),
      const SizedBox(height: 10), Text('Recent notifications', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
      if (_notifications.isEmpty) const Padding(padding: EdgeInsets.all(12), child: Text('No notifications yet. Reminder delivery appears here.')),
      ..._notifications.take(8).map((item) => ListTile(contentPadding: EdgeInsets.zero, leading: const Icon(Icons.notifications_none), title: Text(item.title), subtitle: Text('${item.message}\n${item.createdAt.toLocal()} · ${item.channel} · ${item.status}'))),
      const SizedBox(height: 16), Text('Booking is completed by you on the official railway platform. Email delivery depends on the server configuration.', style: TextStyle(color: Colors.blueGrey.shade500, fontSize: 11)),
    ]));
  }
}

class _BrandMark extends StatelessWidget {
  const _BrandMark();
  @override
  Widget build(BuildContext context) => Container(width: 32, height: 32, alignment: Alignment.center, decoration: const BoxDecoration(color: Color(0xFF246D53), borderRadius: BorderRadius.only(topLeft: Radius.circular(10), topRight: Radius.circular(10), bottomRight: Radius.circular(10), bottomLeft: Radius.circular(3))), child: const Text('R', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800)));
}

class _EmptyCard extends StatelessWidget {
  const _EmptyCard({required this.message});
  final String message;
  @override
  Widget build(BuildContext context) => Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(message, textAlign: TextAlign.center, style: TextStyle(color: Colors.blueGrey.shade600))));
}

class _AuthResult {
  const _AuthResult({required this.email, required this.password, this.username = '', this.register = false});
  final String email;
  final String password;
  final String username;
  final bool register;
}

class _AuthDialog extends StatefulWidget {
  const _AuthDialog();
  @override
  State<_AuthDialog> createState() => _AuthDialogState();
}

class _AuthDialogState extends State<_AuthDialog> {
  final _form = GlobalKey<FormState>();
  final _username = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _register = false;

  @override
  void dispose() { _username.dispose(); _email.dispose(); _password.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(_register ? 'Create your account' : 'Welcome back'),
        content: Form(key: _form, child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (_register) TextFormField(controller: _username, decoration: const InputDecoration(labelText: 'Username'), validator: (value) => value == null || value.trim().isEmpty ? 'Enter a username.' : null),
          TextFormField(controller: _email, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(labelText: 'Email'), validator: (value) => value == null || !value.contains('@') ? 'Enter a valid email.' : null),
          TextFormField(controller: _password, obscureText: true, decoration: const InputDecoration(labelText: 'Password'), validator: (value) => value == null || value.length < 8 ? 'Use at least 8 characters.' : null),
        ]))),
        actions: [TextButton(onPressed: () => setState(() => _register = !_register), child: Text(_register ? 'I have an account' : 'Create account')), FilledButton(onPressed: () { if (_form.currentState?.validate() != true) return; Navigator.pop(context, _AuthResult(email: _email.text.trim(), password: _password.text, username: _username.text.trim(), register: _register)); }, child: Text(_register ? 'Register' : 'Sign in'))],
      );
}
