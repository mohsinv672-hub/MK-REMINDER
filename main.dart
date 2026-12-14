import 'dart:typed_data';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

final FlutterLocalNotificationsPlugin notifs = FlutterLocalNotificationsPlugin();

// ---------- Model ----------
class Reminder {
  String id, title, cat, pri, rep, note;
  DateTime when;
  bool done;

  Reminder({
    required this.id,
    required this.title,
    required this.when,
    this.cat = 'Kaam',
    this.pri = 'mid',
    this.rep = 'none',
    this.note = '',
    this.done = false,
  });

  int get nid => int.parse(id) % 2000000000;

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'when': when.toIso8601String(),
        'cat': cat,
        'pri': pri,
        'rep': rep,
        'note': note,
        'done': done,
      };

  factory Reminder.fromJson(Map<String, dynamic> j) => Reminder(
        id: j['id'],
        title: j['title'],
        when: DateTime.parse(j['when']),
        cat: j['cat'] ?? 'Kaam',
        pri: j['pri'] ?? 'mid',
        rep: j['rep'] ?? 'none',
        note: j['note'] ?? '',
        done: j['done'] ?? false,
      );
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
  await notifs.initialize(const InitializationSettings(android: android, iOS: ios));
  final a = notifs.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
  await a?.requestNotificationsPermission();
  await a?.requestExactAlarmsPermission();
}

Future<void> schedule(Reminder r) async {
  await notifs.cancel(r.nid);
  if (r.done) return;
  final when = tz.TZDateTime.from(r.when, tz.local);
  DateTimeComponents? match;
  if (r.rep == 'daily') match = DateTimeComponents.time;
  if (r.rep == 'weekly') match = DateTimeComponents.dayOfWeekAndTime;
  if (r.rep == 'monthly') match = DateTimeComponents.dayOfMonthAndTime;
  if (match == null && when.isBefore(tz.TZDateTime.now(tz.local))) return;

    final details = NotificationDetails(
    android: AndroidNotificationDetails(
      'alarm_reminders',
      'Alarm Reminders',
      channelDescription: 'Alarm jaisi awaaz wale reminders',
      importance: Importance.max,
      priority: Priority.max,
      category: AndroidNotificationCategory.alarm,
      sound: const UriAndroidNotificationSound('content://settings/system/alarm_alert'),
      audioAttributesUsage: AudioAttributesUsage.alarm,
      additionalFlags: Int32List.fromList(<int>[4]),
    ),
    iOS: const DarwinNotificationDetails(),
  );

  Future<void> go(AndroidScheduleMode mode) => notifs.zonedSchedule(
        r.nid,
        'Yaad dilana',
        r.title,
        when,
        details,
        androidScheduleMode: mode,
        uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
        matchDateTimeComponents: match,
        payload: r.id,
      );

  try {
    await go(AndroidScheduleMode.exactAllowWhileIdle);
  } catch (_) {
    await go(AndroidScheduleMode.inexactAllowWhileIdle);
  }
}

// ---------- App ----------
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initNotifications();
  runApp(const MeriYaad());
}

class MeriYaad extends StatelessWidget {
  const MeriYaad({super.key});

  @override
  Widget build(BuildContext context) {
    const seed = Color(0xFF0F7B6C);
    return MaterialApp(
      title: 'Meri Yaad',
      debugShowCheckedModeBanner: false,
      themeMode: ThemeMode.system,
      theme: ThemeData(useMaterial3: true, colorScheme: ColorScheme.fromSeed(seedColor: seed)),
      darkTheme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: seed, brightness: Brightness.dark),
      ),
      home: const Home(),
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
  static const cats = ['Kaam', 'Personal', 'Health', 'Bill', 'Padhai'];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final p = await SharedPreferences.getInstance();
    final s = p.getString('items');
    if (s != null) {
      items = (jsonDecode(s) as List).map((e) => Reminder.fromJson(Map<String, dynamic>.from(e))).toList();
      for (final r in items) {
        await schedule(r);
      }
    }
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
    await _save();
    setState(() {});
  }

  void _openForm() {
    final title = TextEditingController();
    final note = TextEditingController();
    var date = DateTime.now();
    var time = TimeOfDay.fromDateTime(DateTime.now().add(const Duration(hours: 1)));
    var cat = 'Kaam', pri = 'mid', rep = 'none';

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Padding(
          padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.of(ctx).viewInsets.bottom + MediaQuery.of(ctx).viewPadding.bottom),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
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
                          context: ctx,
                          initialDate: date,
                          firstDate: DateTime(2020),
                          lastDate: DateTime(2100),
                        );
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
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      value: cat,
                      decoration: const InputDecoration(labelText: 'Category', border: OutlineInputBorder()),
                      items: [for (final c in cats) DropdownMenuItem(value: c, child: Text(c))],
                      onChanged: (v) => setS(() => cat = v!),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      value: pri,
                      decoration: const InputDecoration(labelText: 'Priority', border: OutlineInputBorder()),
                      items: const [
                        DropdownMenuItem(value: 'hi', child: Text('Zaroori')),
                        DropdownMenuItem(value: 'mid', child: Text('Normal')),
                        DropdownMenuItem(value: 'lo', child: Text('Kam')),
                      ],
                      onChanged: (v) => setS(() => pri = v!),
                    ),
                  ),
                ]),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: rep,
                  decoration: const InputDecoration(labelText: 'Repeat', border: OutlineInputBorder()),
                  items: const [
                    DropdownMenuItem(value: 'none', child: Text('Nahi')),
                    DropdownMenuItem(value: 'daily', child: Text('Roz')),
                    DropdownMenuItem(value: 'weekly', child: Text('Har hafte')),
                    DropdownMenuItem(value: 'monthly', child: Text('Har mahine')),
                  ],
                  onChanged: (v) => setS(() => rep = v!),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: note,
                  decoration: const InputDecoration(labelText: 'Note (optional)', border: OutlineInputBorder()),
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () async {
                    if (title.text.trim().isEmpty) {
                      ScaffoldMessenger.of(ctx).showSnackBar(
                        const SnackBar(content: Text('Pehle reminder ka naam likho')),
                      );
                      return;
                    }
                    final r = Reminder(
                      id: DateTime.now().millisecondsSinceEpoch.toString(),
                      title: title.text.trim(),
                      when: DateTime(date.year, date.month, date.day, time.hour, time.minute),
                      cat: cat,
                      pri: pri,
                      rep: rep,
                      note: note.text.trim(),
                    );
                    items.add(r);
                    await _save();
                    await schedule(r);
                    if (ctx.mounted) Navigator.pop(ctx);
                    setState(() {});
                  },
                  child: const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Text('Reminder jodo'),
                  ),
                ),
              ],
            ),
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
          title: Text(
            r.title,
            style: TextStyle(
              fontWeight: FontWeight.w600,
              decoration: r.done ? TextDecoration.lineThrough : null,
            ),
          ),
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
      appBar: AppBar(title: const Text('Meri Yaad')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openForm,
        icon: const Icon(Icons.add),
        label: const Text('Reminder jodo'),
      ),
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
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Text('$open baaki, ${items.length - open} ho gaye', style: Theme.of(context).textTheme.bodySmall),
        ),
      ]),
    );
  }
}
