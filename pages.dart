import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:url_launcher/url_launcher.dart';
import 'countries.dart';
import 'main.dart';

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
        body: IndexedStack(index: tab, children: const [Home(), WorldClock(), LiveClock(), Settings()]),
        bottomNavigationBar: NavigationBar(
          selectedIndex: tab,
          onDestinationSelected: (i) => setState(() => tab = i),
          destinations: const [
            NavigationDestination(icon: Icon(Icons.alarm), label: 'Reminder'),
            NavigationDestination(icon: Icon(Icons.public), label: 'World'),
            NavigationDestination(icon: Icon(Icons.watch_later_outlined), label: 'Live'),
            NavigationDestination(icon: Icon(Icons.settings_outlined), label: 'Settings'),
          ],
        ),
      );
}

String clockText(DateTime t, {bool seconds = false}) {
  String two(int n) => n.toString().padLeft(2, '0');
  final h = use24.value ? two(t.hour) : '${t.hour % 12 == 0 ? 12 : t.hour % 12}';
  final sec = seconds ? ':${two(t.second)}' : '';
  final ap = use24.value ? '' : (t.hour < 12 ? ' AM' : ' PM');
  return '$h:${two(t.minute)}$sec$ap';
}

// ---------- World clock ----------

class WorldClock extends StatefulWidget {
  const WorldClock({super.key});
  @override
  State<WorldClock> createState() => _WorldClockState();
}

class _WorldClockState extends State<WorldClock> {
  String q = '';

  @override
  Widget build(BuildContext context) {
    final list = cities.entries
        .where((c) => c.key.toLowerCase().contains(q.toLowerCase()) && tz.timeZoneDatabase.locations.containsKey(c.value))
        .toList();
    return Scaffold(
      appBar: AppBar(title: const Text('World Clock')),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
          child: TextField(
            onChanged: (v) => setState(() => q = v),
            decoration: InputDecoration(
              hintText: 'Country dhoondo (${cities.length})',
              prefixIcon: const Icon(Icons.search),
              border: const OutlineInputBorder(),
              isDense: true,
            ),
          ),
        ),
        Expanded(
          child: StreamBuilder(
            stream: Stream.periodic(const Duration(seconds: 1)),
            builder: (context, _) => ListView.builder(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              itemCount: list.length,
              itemBuilder: (context, i) {
                final c = list[i];
                final t = tz.TZDateTime.now(tz.getLocation(c.value));
                final day = t.hour >= 6 && t.hour < 18;
                return Card(
                  child: ListTile(
                    leading: Icon(day ? Icons.wb_sunny : Icons.nightlight_round,
                        color: Theme.of(context).colorScheme.primary),
                    title: Text(c.key),
                    subtitle: Text('${t.day}/${t.month}/${t.year}'),
                    trailing: Text(clockText(t), style: const TextStyle(fontSize: 22)),
                  ),
                );
              },
            ),
          ),
        ),
      ]),
    );
  }
}

// ---------- Live clock ----------
class LiveClock extends StatelessWidget {
  const LiveClock({super.key});

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    const days = ['Somvaar', 'Mangalvaar', 'Budhvaar', 'Guruvaar', 'Shukravaar', 'Shanivaar', 'Ravivaar'];
    return Scaffold(
      appBar: AppBar(title: const Text('Live Clock')),
      body: StreamBuilder(
        stream: Stream.periodic(const Duration(seconds: 1)),
        builder: (context, _) {
          final t = DateTime.now();
          return Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              CustomPaint(size: const Size(260, 260), painter: Dial(t, accent)),
              const SizedBox(height: 32),
              Text(clockText(t, seconds: true), style: TextStyle(fontSize: 42, color: accent)),
              Text('${days[t.weekday - 1]}, ${t.day}/${t.month}/${t.year}', style: const TextStyle(fontSize: 18)),
            ]),
          );
        },
      ),
    );
  }
}

class Dial extends CustomPainter {
  final DateTime t;
  final Color accent;
  Dial(this.t, this.accent);

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2;
    final p = Paint()
      ..color = accent
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawCircle(c, r, p..strokeWidth = 4);
    void line(double turn, double from, double to, double width, Color color) {
      final d = Offset.fromDirection(turn * 6.283185 - 1.570796);
      canvas.drawLine(c + d * (r * from), c + d * (r * to), p..strokeWidth = width..color = color);
    }

    for (var i = 0; i < 12; i++) {
      line(i / 12, 0.86, 0.94, 3, accent);
    }
    line((t.hour % 12 + t.minute / 60) / 12, 0, 0.5, 7, Colors.white);
    line((t.minute + t.second / 60) / 60, 0, 0.72, 4, Colors.white);
    line(t.second / 60, 0, 0.82, 2, accent);
    canvas.drawCircle(c, 6, Paint()..color = accent);
  }

  @override
  bool shouldRepaint(Dial old) => true;
}

// ---------- Settings ----------
class Settings extends StatefulWidget {
  const Settings({super.key});
  @override
  State<Settings> createState() => _SettingsState();
}

class _SettingsState extends State<Settings> {
  Future<SharedPreferences> get prefs => SharedPreferences.getInstance();

  Widget head(String s) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
        child: Text(s, style: TextStyle(color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.bold)),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Settings')),
        body: ListView(children: [
          head('Theme'),
          for (final e in themes.entries)
            RadioListTile<String>(
              value: e.key,
              groupValue: themeKey.value,
              title: Text(e.value.$1),
              secondary: CircleAvatar(radius: 12, backgroundColor: e.value.$2),
              onChanged: (v) async {
                themeKey.value = v!;
                (await prefs).setString('theme', v);
              },
            ),
          head('Clock aur Alarm'),
          SwitchListTile(
            title: const Text('24 ghante wala time'),
            value: use24.value,
            onChanged: (v) async {
              setState(() => use24.value = v);
              (await prefs).setBool('h24', v);
            },
          ),
          ListTile(
            title: const Text('Default alarm sound'),
            trailing: DropdownButton<String>(
              value: defaultSnd,
              items: [for (final e in sounds.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
              onChanged: (v) async {
                setState(() => defaultSnd = v!);
                (await prefs).setString('snd', v!);
              },
            ),
          ),
          head('Developer'),
          const ListTile(leading: Icon(Icons.code), title: Text('MOHSIN MK'), subtitle: Text('Developer')),
          ListTile(
            leading: const Icon(Icons.camera_alt_outlined),
            title: const Text('Contact: Instagram'),
            subtitle: const Text('@mohsinmk56'),
            trailing: const Icon(Icons.open_in_new),
            onTap: () => launchUrl(Uri.parse('https://www.instagram.com/mohsinmk56'),
                mode: LaunchMode.externalApplication),
          ),
        ]),
      );
}
// END OF FILE
