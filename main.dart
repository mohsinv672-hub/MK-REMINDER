import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import 'package:url_launcher/url_launcher.dart';

final FlutterLocalNotificationsPlugin notifs = FlutterLocalNotificationsPlugin();
void Function(String?)? onAlarm;

const sounds = {'alarm': 'Phone ka alarm', 'ring': 'Phone ki ringtone', 'beep': 'Digital beep', 'bell': 'Ghanti', 'soft': 'Soft tune'};
const themes = {
  'gold': ('Black Gold', Color(0xFFD4AF37), Color(0xFF0B0B0C)),
  'blue': ('Midnight Blue', Color(0xFF7DB4FF), Color(0xFF0A1020)),
  'purple': ('Royal Purple', Color(0xFFC9A7FF), Color(0xFF140D22)),
  'green': ('Emerald', Color(0xFF5FE0B0), Color(0xFF06140F)),
};
final themeKey = ValueNotifier<String>('gold');
final use24 = ValueNotifier<bool>(false);
String defaultSnd = 'alarm';

AndroidNotificationSound _sound(String k) {
  if (k == 'alarm') return const UriAndroidNotificationSound('content://settings/system/alarm_alert');
  if (k == 'ring') return const UriAndroidNotificationSound('content://settings/system/ringtone');
  return RawResourceAndroidNotificationSound('tone_$k');
}

// ---------- Model ----------
class Reminder {
  String id, title, cat, pri, rep, note, snd;
  DateTime when;
  bool done;

  Reminder({required this.id, required this.title, required this.when, this.cat = 'Kaam',
      this.pri = 'mid', this.rep = 'none', this.note = '', this.done = false, this.snd = 'alarm'});

  int get nid => int.parse(id) % 2000000000;
  int get snoozeId => nid + 1;

  Map<String, dynamic> toJson() => {'id': id, 'title': title, 'when': when.toIso8601String(),
        'cat': cat, 'pri': pri, 'rep': rep, 'note': note, 'done': done, 'snd': snd};

  factory Reminder.fromJson(Map<String, dynamic> j) => Reminder(
      id: j['id'], title: j['title'], when: DateTime.parse(j['when']), cat: j['cat'] ?? 'Kaam',
      pri: j['pri'] ?? 'mid', rep: j['rep'] ?? 'none', note: j['note'] ?? '', done: j['done'] ?? false, snd: j['snd'] ?? 'alarm');
}

// ---------- Notifications ----------
tz.Location _localLocation() {
  final now = DateTime.now();
  final later = now.add(const Duration(days: 182));
  for (final loc in tz.timeZoneDatabase.locations.values) {
    if (loc.timeZone(now.millisecondsSinceEpoch).offset == now.timeZoneOffset.inMilliseconds &&
        loc.timeZone(later.millisecondsSinceEpoch).offset == later.timeZoneOffset.inMilliseconds) {
      return loc;
    }
  }
  return tz.UTC;
}

Future<void> initNotifications() async {
  tzdata.initializeTimeZones();
  tz.setLocalLocation(_localLocation());
  const android = AndroidInitializationSettings('@mipmap/ic_launcher');
  const ios = DarwinInitializationSettings();
  await notifs.initialize(
    const InitializationSettings(android: android, iOS: ios),
    onDidReceiveNotificationResponse: (res) => onAlarm?.call(res.payload),
  );
  final a = notifs.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
  await a?.requestNotificationsPermission();
  await a?.requestExactAlarmsPermission();
}

Future<void> _zoned(int nid, Reminder r, tz.TZDateTime when, DateTimeComponents? match) async {
  final details = NotificationDetails(
    android: AndroidNotificationDetails(
      'alarm_${r.snd}',
      'Alarm: ${sounds[r.snd]}',
      channelDescription: 'Alarm jaisi awaaz wale reminders',
      importance: Importance.max,
      priority: Priority.max,
      category: AndroidNotificationCategory.alarm,
      visibility: NotificationVisibility.public,
      fullScreenIntent: true,
      ongoing: true,
      autoCancel: false,
      sound: _sound(r.snd),
      audioAttributesUsage: AudioAttributesUsage.alarm,
      additionalFlags: Int32List.fromList(<int>[4]),
    ),
    iOS: const DarwinNotificationDetails(),
  );

  Future<void> go(AndroidScheduleMode mode) => notifs.zonedSchedule(
        nid, 'Yaad dilana', r.title, when, details,
        androidScheduleMode: mode,
        uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
        matchDateTimeComponents: match,
        payload: r.id,
      );

  try {
    await go(AndroidScheduleMode.alarmClock);
  } catch (_) {
    await go(AndroidScheduleMode.inexactAllowWhileIdle);
  }
}

Future<void> schedule(Reminder r) async {
  await notifs.cancel(r.nid);
  if (r.done) {
    await notifs.cancel(r.snoozeId);
    return;
  }
  final when = tz.TZDateTime.from(r.when, tz.local);
  DateTimeComponents? match;
  if (r.rep == 'daily') match = DateTimeComponents.time;
  if (r.rep == 'weekly') match = DateTimeComponents.dayOfWeekAndTime;
  if (r.rep == 'monthly') match = DateTimeComponents.dayOfMonthAndTime;
  if (match == null && when.isBefore(tz.TZDateTime.now(tz.local))) return;
  await _zoned(r.nid, r, when, match);
}

// ---------- App ----------
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initNotifications();
  final p = await SharedPreferences.getInstance();
  final saved = p.getString('theme');
  if (themes.containsKey(saved)) themeKey.value = saved!;
  use24.value = p.getBool('h24') ?? false;
  defaultSnd = p.getString('snd') ?? 'alarm';
  runApp(const MeriYaad());
}

class MeriYaad extends StatelessWidget {
  const MeriYaad({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([themeKey, use24]),
        builder: (context, _) {
          final key = themeKey.value;
          final (_, accent, bg) = themes[key]!;
          final scheme = ColorScheme.fromSeed(seedColor: accent, brightness: Brightness.dark)
              .copyWith(primary: accent, onPrimary: Colors.black, surface: bg);
          return MaterialApp(
            title: 'Mohsin Reminder',
            debugShowCheckedModeBanner: false,
            theme: ThemeData(
              useMaterial3: true,
              colorScheme: scheme,
              scaffoldBackgroundColor: bg,
              appBarTheme: AppBarTheme(
                backgroundColor: bg,
                centerTitle: true,
                titleTextStyle: TextStyle(color: accent, fontSize: 24, fontWeight: FontWeight.w600, letterSpacing: 1),
              ),
              floatingActionButtonTheme: FloatingActionButtonThemeData(backgroundColor: accent, foregroundColor: Colors.black),
            ),
            builder: (c, child) => MediaQuery(
              data: MediaQuery.of(c).copyWith(alwaysUse24HourFormat: use24.value),
              child: child!,
            ),
            home: const Shell(),
          );
        },
      );
}

// ---------- Alarm screen ----------
class AlarmScreen extends StatelessWidget {
  final Reminder r;
  const AlarmScreen(this.r, {super.key});

  @override
  Widget build(BuildContext context) {
    final time = TimeOfDay.now().format(context);
    return PopScope(
      canPop: false,
      child: Scaffold(
                body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const Spacer(),
              const Icon(Icons.alarm, size: 96, color: Theme.of(context).colorScheme.primary),
              const SizedBox(height: 24),
              Text(time, textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 56, color: Colors.white, fontWeight: FontWeight.bold)),
              const SizedBox(height: 16),
              Text(r.title, textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 30, color: Colors.white)),
              if (r.note.isNotEmpty)
                Text(r.note, textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 18, color: Colors.white70)),
              const Spacer(),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white,
                    padding: const EdgeInsets.all(22)),
                onPressed: () => Navigator.pop(context, 'stop'),
                child: const Text('Band karo', style: TextStyle(fontSize: 22)),
              ),
              const SizedBox(height: 16),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: Colors.amber, foregroundColor: Colors.black,
                    padding: const EdgeInsets.all(22)),
                onPressed: () => Navigator.pop(context, 'snooze'),
                child: const Text('10 minute baad', style: TextStyle(fontSize: 22)),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  List<Reminder> items = [];
  String filter = 'all';
  bool ringing = false;
  Timer? timer;
  static const cats = ['Kaam', 'Personal', 'Health', 'Bill', 'Padhai'];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    timer?.cancel();
    onAlarm = null;
    super.dispose();
  }

  Future<Set<int?>> _activeIds() async {
    try {
      return (await notifs.getActiveNotifications()).map((n) => n.id).toSet();
    } catch (_) {
      return {};
    }
  }

  Future<void> _load() async {
    final p = await SharedPreferences.getInstance();
    final s = p.getString('items');
    if (s != null) {
      items = (jsonDecode(s) as List).map((e) => Reminder.fromJson(Map<String, dynamic>.from(e))).toList();
    }
    final active = await _activeIds();
    for (final r in items) {
      // baj rahe alarm ko dobara schedule mat karo, warna awaaz band ho jaati hai
      if (!active.contains(r.nid)) await schedule(r);
    }
    if (!mounted) return;
    setState(() {});
    onAlarm = _ring;
    final launch = await notifs.getNotificationAppLaunchDetails();
    if (launch?.didNotificationLaunchApp ?? false) _ring(launch!.notificationResponse?.payload);
    timer = Timer.periodic(const Duration(seconds: 3), (_) => _checkRinging());
  }

  Future<void> _checkRinging() async {
    if (ringing) return;
    final active = await _activeIds();
    for (final r in items) {
      if (active.contains(r.nid) || active.contains(r.snoozeId)) {
        _ring(r.id);
        return;
      }
    }
  }

  Future<void> _ring(String? id) async {
    if (ringing || !mounted) return;
    final found = items.where((e) => e.id == id && !e.done);
    if (found.isEmpty) return;
    final r = found.first;
    ringing = true;
    final action = await Navigator.of(context)
        .push<String>(MaterialPageRoute(builder: (_) => AlarmScreen(r)));
    await notifs.cancel(r.snoozeId);
    await notifs.cancel(r.nid);
    if (action == 'stop' && r.rep == 'none') r.done = true;
    await _save();
    await schedule(r); // repeat wale ka agla alarm
    if (action == 'snooze') {
      final later = tz.TZDateTime.now(tz.local).add(const Duration(minutes: 10));
      await _zoned(r.snoozeId, r, later, null);
    }
    ringing = false;
    if (mounted) setState(() {});
  }

  Future<void> _save() async {
    final p = await SharedPreferences.getInstance();
    await p.setString('items', jsonEncode(items.map((e) => e.toJson()).toList()));
  }

  bool _sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

  Future<void> _toggle(Reminder r, bool v) async {
    r.done = v;
    await _save();
    await schedule(r);
    setState(() {});
  }

  Future<void> _delete(Reminder r) async {
    items.remove(r);
    await notifs.cancel(r.nid);
    await notifs.cancel(r.snoozeId);
    await _save();
    setState(() {});
  }

  void _openForm() {
    final title = TextEditingController();
    final note = TextEditingController();
    var date = DateTime.now();
    var time = TimeOfDay.fromDateTime(DateTime.now().add(const Duration(hours: 1)));
    var cat = 'Kaam', pri = 'mid', rep = 'none', snd = defaultSnd;

    DropdownButtonFormField<String> drop(String label, String value, Map<String, String> options,
            void Function(String?) onChanged) =>
        DropdownButtonFormField<String>(
          value: value,
          decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
          items: [for (final o in options.entries) DropdownMenuItem(value: o.key, child: Text(o.value))],
          onChanged: onChanged,
        );

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Padding(
          padding: EdgeInsets.fromLTRB(16, 16, 16,
              16 + MediaQuery.of(ctx).viewInsets.bottom + MediaQuery.of(ctx).viewPadding.bottom),
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              TextField(
                controller: title,
                autofocus: true,
                decoration: const InputDecoration(labelText: 'Kya yaad dilana hai?', border: OutlineInputBorder()),
              ),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.calendar_today, size: 18),
                    label: Text('${date.day}/${date.month}/${date.year}'),
                    onPressed: () async {
                      final d = await showDatePicker(
                          context: ctx, initialDate: date, firstDate: DateTime(2020), lastDate: DateTime(2100));
                      if (d != null) setS(() => date = d);
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.access_time, size: 18),
                    label: Text(time.format(ctx)),
                    onPressed: () async {
                      final t = await showTimePicker(context: ctx, initialTime: time);
                      if (t != null) setS(() => time = t);
                    },
                  ),
                ),
              ]),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(child: drop('Category', cat, {for (final c in cats) c: c}, (v) => setS(() => cat = v!))),
                const SizedBox(width: 10),
                Expanded(child: drop('Priority', pri, const {'hi': 'Zaroori', 'mid': 'Normal', 'lo': 'Kam'},
                    (v) => setS(() => pri = v!))),
              ]),
              const SizedBox(height: 12),
              drop('Repeat', rep, const {'none': 'Nahi', 'daily': 'Roz', 'weekly': 'Har hafte', 'monthly': 'Har mahine'},
                  (v) => setS(() => rep = v!)),
              const SizedBox(height: 12),
              drop('Alarm sound', snd, sounds, (v) => setS(() => snd = v!)),
              const SizedBox(height: 12),
              TextField(
                controller: note,
                decoration: const InputDecoration(labelText: 'Note (optional)', border: OutlineInputBorder()),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () async {
                  if (title.text.trim().isEmpty) return;
                  final r = Reminder(
                    id: DateTime.now().millisecondsSinceEpoch.toString(),
                    title: title.text.trim(),
                    when: DateTime(date.year, date.month, date.day, time.hour, time.minute),
                    cat: cat,
                    pri: pri,
                    rep: rep,
                    note: note.text.trim(),
                    snd: snd,
                  );
                  items.add(r);
                  await _save();
                  await schedule(r);
                  if (ctx.mounted) Navigator.pop(ctx);
                  setState(() {});
                },
                child: const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: Text('Reminder jodo')),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _tile(Reminder r) {
    final late = !r.done && r.rep == 'none' && r.when.isBefore(DateTime.now());
    final color = r.pri == 'hi' ? Colors.deepOrange : (r.pri == 'lo' ? Colors.green : Colors.amber.shade800);
    final w = r.when;
    final repNames = {'daily': 'Roz', 'weekly': 'Har hafte', 'monthly': 'Har mahine'};
    final sub = StringBuffer('${w.day}/${w.month}/${w.year}, ${TimeOfDay.fromDateTime(w).format(context)}  |  ${r.cat}');
    if (r.rep != 'none') sub.write('  |  ${repNames[r.rep]}');
    if (r.note.isNotEmpty) sub.write('\n${r.note}');
    if (late) sub.write('\nSamay nikal gaya');

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Container(
        decoration: BoxDecoration(border: Border(left: BorderSide(color: color, width: 5))),
        child: ListTile(
          leading: Checkbox(value: r.done, onChanged: (v) => _toggle(r, v ?? false)),
          title: Text(r.title,
              style: TextStyle(fontWeight: FontWeight.w600, decoration: r.done ? TextDecoration.lineThrough : null)),
          subtitle: Text(sub.toString()),
          trailing: IconButton(icon: const Icon(Icons.delete_outline), onPressed: () => _delete(r)),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final list = items.where((r) {
      switch (filter) {
        case 'today':
          return _sameDay(r.when, now);
        case 'open':
          return !r.done;
        case 'done':
          return r.done;
        default:
          return true;
      }
    }).toList()
      ..sort((a, b) => a.when.compareTo(b.when));
    final open = items.where((r) => !r.done).length;

    return Scaffold(
      appBar: AppBar(title: const Text('Mohsin Reminder')),
      floatingActionButton: FloatingActionButton.extended(
          onPressed: _openForm, icon: const Icon(Icons.add), label: const Text('Reminder jodo')),
      body: Column(children: [
        SizedBox(
          height: 52,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            children: [
              for (final f in const {'all': 'Sab', 'today': 'Aaj', 'open': 'Baaki', 'done': 'Ho gaya'}.entries)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(f.value),
                    selected: filter == f.key,
                    onSelected: (_) => setState(() => filter = f.key),
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: list.isEmpty
              ? const Center(child: Text('Abhi kuch nahi hai. Neeche se pehla reminder jodo.'))
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 90),
                  itemCount: list.length,
                  itemBuilder: (c, i) => _tile(list[i]),
                ),
        ),
        SafeArea(
          top: false,
          child: Text('$open baaki, ${items.length - open} ho gaye', style: Theme.of(context).textTheme.bodySmall),
        ),
      ]),
    );
  }
}

// ---------- Tabs ----------
class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int tab = 0;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: IndexedStack(index: tab, children: const [Home(), WorldClock(), LiveClock(), 
