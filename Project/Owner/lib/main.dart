import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart';

void main() {
  runApp(const OwnerApp());
}

class OwnerApp extends StatelessWidget {
  const OwnerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ScheduleCalendar Owner Dashboard',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue),
        useMaterial3: true,
      ),
      home: const OwnerDashboardPage(),
    );
  }
}

class OwnerDashboardPage extends StatefulWidget {
  const OwnerDashboardPage({super.key});

  @override
  State<OwnerDashboardPage> createState() => _OwnerDashboardPageState();
}

class _OwnerDashboardPageState extends State<OwnerDashboardPage> {
  final List<Map<String, dynamic>> _inquiries = [
    {'id': 'INQ-101', 'category': 'UI / Design', 'subject': 'Dark mode contrast', 'details': 'Improve dark mode contrast.', 'status': 'Eligible for Copilot', 'date': '2026-11-30 14:10'},
    {'id': 'INQ-102', 'category': 'Bug Report', 'subject': 'Timezone offset', 'details': 'Shift timezone discrepancy.', 'status': 'Needs Approval', 'date': '2026-11-30 12:45'}
  ];
  final List<String> _mergeVersions = ['v1.12.4 (cd79afa)', 'v1.12.3 (18acbb0)', 'v1.12.2 (ae3f593)'];
  String? _selectedVersion = 'v1.12.4 (cd79afa)';
  bool _autoEditUi = true;
  bool _autoEditBug = true;

  void _saveConditions() {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Conditions applied!'), backgroundColor: Colors.green));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('ScheduleCalendar — Owner Dashboard'), backgroundColor: Colors.blue, foregroundColor: Colors.white),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Copilot Main Merge Version Selector', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      value: _selectedVersion,
                      decoration: const InputDecoration(border: OutlineInputBorder()),
                      items: _mergeVersions.map((v) => DropdownMenuItem(value: v, child: Text(v))).toList(),
                      onChanged: (val) => setState(() => _selectedVersion = val),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Inquiry Auto-Edit Condition Controls', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                        ElevatedButton.icon(
                          onPressed: _saveConditions,
                          icon: const Icon(Icons.check, color: Colors.white),
                          label: const Text('Apply'),
                          style: ElevatedButton.styleFrom(backgroundColor: Colors.green, foregroundColor: Colors.white),
                        ),
                      ],
                    ),
                    SwitchListTile(title: const Text('Auto-assign UI Improvements'), value: _autoEditUi, onChanged: (v) => setState(() => _autoEditUi = v)),
                    SwitchListTile(title: const Text('Auto-assign Bug Reports'), value: _autoEditBug, onChanged: (v) => setState(() => _autoEditBug = v)),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('All Submitted Inquiries', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 12),
                    ListView.separated(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: _inquiries.length,
                      separatorBuilder: (_, __) => const Divider(),
                      itemBuilder: (_, index) {
                        final inq = _inquiries[index];
                        return ListTile(
                          title: Text('[${inq['id']}] ${inq['subject']}', style: const TextStyle(fontWeight: FontWeight.bold)),
                          subtitle: Text('${inq['category']} - ${inq['details']}'),
                          trailing: Text(inq['status'], style: TextStyle(color: inq['status'] == 'Eligible for Copilot' ? Colors.green : Colors.orange, fontWeight: FontWeight.bold)),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
