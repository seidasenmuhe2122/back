import 'package:flutter/material.dart';

import '../config/ad_build_config.dart';
import '../services/admin_control_service.dart';
import '../services/admin_feedback_service.dart';

class AdminControlCenterScreen extends StatefulWidget {
  const AdminControlCenterScreen({super.key, this.service});

  final AdminControlService? service;

  @override
  State<AdminControlCenterScreen> createState() =>
      _AdminControlCenterScreenState();
}

class _AdminControlCenterScreenState extends State<AdminControlCenterScreen>
    with SingleTickerProviderStateMixin {
  late final AdminControlService _service =
      widget.service ?? AdminControlService();
  late final TabController _tabs = TabController(length: 6, vsync: this);

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Admin Control Center'),
        bottom: TabBar(
          controller: _tabs,
          isScrollable: true,
          tabs: const [
            Tab(text: 'Feedback'),
            Tab(text: 'Users'),
            Tab(text: 'Settings'),
            Tab(text: 'Analytics'),
            Tab(text: 'Ads'),
            Tab(text: 'Audit log'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabs,
        children: [
          _FeedbackPanel(),
          _UsersPanel(service: _service),
          _SettingsPanel(service: _service),
          _AnalyticsPanel(service: _service),
          _AdsPanel(service: _service),
          _AuditPanel(service: _service),
        ],
      ),
    );
  }
}

class _FeedbackPanel extends StatefulWidget {
  @override
  State<_FeedbackPanel> createState() => _FeedbackPanelState();
}

class _FeedbackPanelState extends State<_FeedbackPanel> {
  final _service = AdminFeedbackService();
  final _search = TextEditingController();
  String _status = 'all';
  late Future<List<AdminFeedbackItem>> _future = _service.loadFeedback(
    status: _status,
  );

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _reload() {
    setState(() {
      _future = _service.loadFeedback(status: _status, search: _search.text);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _search,
                  decoration: const InputDecoration(
                    labelText: 'Search feedback',
                    prefixIcon: Icon(Icons.search),
                    border: OutlineInputBorder(),
                  ),
                  onSubmitted: (_) => _reload(),
                ),
              ),
              const SizedBox(width: 8),
              DropdownButton<String>(
                value: _status,
                items: const [
                  DropdownMenuItem(value: 'all', child: Text('All')),
                  DropdownMenuItem(value: 'open', child: Text('Open')),
                  DropdownMenuItem(value: 'reviewed', child: Text('Reviewed')),
                  DropdownMenuItem(value: 'resolved', child: Text('Resolved')),
                  DropdownMenuItem(value: 'archived', child: Text('Archived')),
                ],
                onChanged: (value) {
                  if (value != null) {
                    _status = value;
                    _reload();
                  }
                },
              ),
            ],
          ),
        ),
        Expanded(
          child: FutureBuilder<List<AdminFeedbackItem>>(
            future: _future,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snapshot.hasError) {
                return Center(
                  child: OutlinedButton(
                    onPressed: _reload,
                    child: const Text('Retry'),
                  ),
                );
              }
              final items = snapshot.data ?? const <AdminFeedbackItem>[];
              if (items.isEmpty) {
                return const Center(child: Text('No feedback found.'));
              }
              return RefreshIndicator(
                onRefresh: () async => _reload(),
                child: ListView.builder(
                  itemCount: items.length,
                  itemBuilder: (context, index) {
                    final item = items[index];
                    return Card(
                      margin: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 5,
                      ),
                      child: ExpansionTile(
                        title: Text(
                          item.name.isEmpty ? 'Anonymous' : item.name,
                        ),
                        subtitle: Text('${item.category} · ${item.status}'),
                        children: [
                          Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(item.message),
                                const SizedBox(height: 12),
                                Wrap(
                                  spacing: 8,
                                  children: [
                                    OutlinedButton(
                                      onPressed: () =>
                                          _changeStatus(item, 'reviewed'),
                                      child: const Text('Review'),
                                    ),
                                    FilledButton(
                                      onPressed: () =>
                                          _changeStatus(item, 'resolved'),
                                      child: const Text('Resolve'),
                                    ),
                                    TextButton(
                                      onPressed: () =>
                                          _changeStatus(item, 'archived'),
                                      child: const Text('Archive'),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Future<void> _changeStatus(AdminFeedbackItem item, String status) async {
    try {
      await _service.reviewFeedback(id: item.id, status: status);
      if (!mounted) return;
      _reload();
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Feedback marked $status.')));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Unable to update feedback.'),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    }
  }
}

class _UsersPanel extends StatefulWidget {
  const _UsersPanel({required this.service});
  final AdminControlService service;

  @override
  State<_UsersPanel> createState() => _UsersPanelState();
}

class _UsersPanelState extends State<_UsersPanel> {
  final _search = TextEditingController();
  late Future<List<Map<String, dynamic>>> _future = widget.service.users();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _reload() =>
      setState(() => _future = widget.service.users(search: _search.text));

  Future<void> _setActive(Map<String, dynamic> user, bool active) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('${active ? 'Mark profile active' : 'Mark profile inactive'}?'),
        content: Text('This updates the Firestore user profile for ${user['username']}. It does not disable or delete the Firebase Authentication account.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(active ? 'Mark inactive' : 'Mark active'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await widget.service.updateUser(
        user['uid']?.toString() ?? user['id'].toString(),
        isActive: active,
      );
      if (!mounted) return;
      _reload();
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('App access status updated.')));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Unable to update account.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: TextField(
            controller: _search,
            decoration: const InputDecoration(
              labelText: 'Search users',
              prefixIcon: Icon(Icons.search),
              border: OutlineInputBorder(),
            ),
            onSubmitted: (_) => _reload(),
          ),
        ),
        Expanded(
          child: FutureBuilder<List<Map<String, dynamic>>>(
            future: _future,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snapshot.hasError) {
                return Center(
                  child: OutlinedButton(
                    onPressed: _reload,
                    child: const Text('Retry'),
                  ),
                );
              }
              final users = snapshot.data ?? const <Map<String, dynamic>>[];
              if (users.isEmpty) {
                return const Center(child: Text('No users found.'));
              }
              return RefreshIndicator(
                onRefresh: () async => _reload(),
                child: ListView.builder(
                  itemCount: users.length,
                  itemBuilder: (context, index) {
                    final user = users[index];
                    final active = user['is_active'] == true;
                    return Card(
                      margin: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 5,
                      ),
                      child: ListTile(
                        title: Text(user['username']?.toString() ?? ''),
                        subtitle: Text(
                          '${user['email']} · ${user['role']} · '
                          '${active ? 'Active profile' : 'Inactive profile'}',
                        ),
                        trailing: user['canManage'] == true
                            ? OutlinedButton(
                                onPressed: () => _setActive(user, !active),
                                child: Text(active ? 'Mark inactive' : 'Mark active'),
                              )
                            : const Text('Read only'),
                      ),
                    );
                  },
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _SettingsPanel extends StatefulWidget {
  const _SettingsPanel({required this.service});
  final AdminControlService service;
  @override
  State<_SettingsPanel> createState() => _SettingsPanelState();
}

class _SettingsPanelState extends State<_SettingsPanel> {
  late Future<Map<String, dynamic>> _future = widget.service.settings();
  final _maintenanceMessage = TextEditingController();
  bool _saving = false;
  bool _initialized = false;
  void _reload() => setState(() {
    _initialized = false;
    _future = widget.service.settings();
  });

  @override
  void dispose() {
    _maintenanceMessage.dispose();
    super.dispose();
  }

  Future<void> _save(Map<String, dynamic> changes) async {
    setState(() => _saving = true);
    try {
      await widget.service.updateSettings(changes);
      if (!mounted) return;
      _reload();
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Settings saved.')));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Unable to save settings.'),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Map<String, dynamic>>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(
            child: OutlinedButton(
              onPressed: _reload,
              child: const Text('Retry'),
            ),
          );
        }
        final settings = snapshot.data ?? const <String, dynamic>{};
        final canManage = settings['canManageSettings'] == true;
        if (!_initialized) {
          _maintenanceMessage.text = (settings['maintenance_message'] ?? '').toString();
          _initialized = true;
        }
        return RefreshIndicator(
          onRefresh: () async => _reload(),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                child: SwitchListTile(
                  value: settings['maintenance_mode'] == true,
                  onChanged: _saving || !canManage
                      ? null
                      : (value) => _save({'maintenance_mode': value}),
                  title: const Text('Maintenance mode'),
                  subtitle: const Text(
                    'Blocks public access while administrators can still sign in',
                  ),
                ),
              ),
              Card(
                child: SwitchListTile(
                  value: settings['ads_enabled'] == true,
                  onChanged: _saving || !canManage
                      ? null
                      : (value) => _save({'ads_enabled': value}),
                  title: const Text('Ads enabled'),
                  subtitle: const Text('Native SDK/build limits still apply'),
                ),
              ),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextField(
                        controller: _maintenanceMessage,
                        readOnly: !canManage,
                        maxLines: 3,
                        maxLength: 500,
                        decoration: const InputDecoration(
                          labelText: 'Maintenance message',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      Align(
                        alignment: Alignment.centerRight,
                        child: FilledButton.icon(
                          onPressed: _saving || !canManage
                              ? null
                              : () => _save({'maintenance_message': _maintenanceMessage.text.trim()}),
                          icon: const Icon(Icons.save_outlined),
                          label: const Text('Save maintenance message'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Card(
                child: ListTile(
                  title: const Text('App settings'),
                  subtitle: Text(
                    'App: ${settings['app_name'] ?? ''}\n'
                    'Maintenance message: ${settings['maintenance_message'] ?? ''}',
                  ),
                ),
              ),
              if (_saving)
                const Padding(
                  padding: EdgeInsets.all(12),
                  child: Center(child: CircularProgressIndicator()),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _AnalyticsPanel extends StatefulWidget {
  const _AnalyticsPanel({required this.service});
  final AdminControlService service;
  @override
  State<_AnalyticsPanel> createState() => _AnalyticsPanelState();
}

class _AnalyticsPanelState extends State<_AnalyticsPanel> {
  String _timeframe = 'daily';
  late Future<Map<String, dynamic>> _future = widget.service.analytics(
    timeframe: _timeframe,
  );
  void _reload() =>
      setState(() => _future = widget.service.analytics(timeframe: _timeframe));

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: DropdownButton<String>(
            value: _timeframe,
            items: const [
              DropdownMenuItem(value: 'hourly', child: Text('Hourly')),
              DropdownMenuItem(value: 'daily', child: Text('Daily')),
              DropdownMenuItem(value: 'weekly', child: Text('Weekly')),
              DropdownMenuItem(value: 'monthly', child: Text('Monthly')),
              DropdownMenuItem(value: 'all', child: Text('All time')),
            ],
            onChanged: (value) {
              if (value != null) {
                _timeframe = value;
                _reload();
              }
            },
          ),
        ),
        Expanded(
          child: FutureBuilder<Map<String, dynamic>>(
            future: _future,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snapshot.hasError) {
                return Center(
                  child: OutlinedButton(
                    onPressed: _reload,
                    child: const Text('Retry'),
                  ),
                );
              }
              final payload = snapshot.data ?? const <String, dynamic>{};
              return RefreshIndicator(
                onRefresh: () async => _reload(),
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    for (final entry in payload.entries)
                      if (entry.value is Map)
                        Card(
                          child: ListTile(
                            title: Text(entry.key.toString()),
                            subtitle: Text(entry.value.toString()),
                          ),
                        )
                      else
                        Card(
                          child: ListTile(
                            title: Text(entry.key.toString()),
                            subtitle: Text(entry.value.toString()),
                          ),
                        ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _AdsPanel extends StatefulWidget {
  const _AdsPanel({required this.service});
  final AdminControlService service;
  @override
  State<_AdsPanel> createState() => _AdsPanelState();
}

class _AdsPanelState extends State<_AdsPanel> {
  late Future<Map<String, dynamic>> _future = widget.service.settings();
  final _banner = TextEditingController();
  final _native = TextEditingController();
  final _interstitial = TextEditingController();
  final _rewarded = TextEditingController();
  bool _saving = false;
  bool _initialized = false;

  @override
  void dispose() {
    _banner.dispose();
    _native.dispose();
    _interstitial.dispose();
    _rewarded.dispose();
    super.dispose();
  }

  void _reload() {
    setState(() {
      _initialized = false;
      _future = widget.service.settings();
    });
  }

  Future<void> _save({bool? enabled}) async {
    final unitPattern = RegExp(r'^ca-app-pub-\d{16}/\d{10}$');
    final values = <String, String>{
      'banner_ad_unit_id': _banner.text.trim(),
      'native_ad_unit_id': _native.text.trim(),
      'interstitial_ad_unit_id': _interstitial.text.trim(),
      'rewarded_ad_unit_id': _rewarded.text.trim(),
    };
    for (final entry in values.entries) {
      if (entry.value.isNotEmpty && !unitPattern.hasMatch(entry.value)) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Invalid AdMob ID: ${entry.key.replaceAll('_', ' ')}')),
        );
        return;
      }
    }
    if (enabled == true && !unitPattern.hasMatch(values['banner_ad_unit_id'] ?? '')) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter a valid production banner Ad Unit ID before enabling ads.')),
      );
      return;
    }
    setState(() => _saving = true);
    try {
      await widget.service.updateSettings({
        ...values,
        if (enabled != null) 'ads_enabled': enabled,
      });
      if (!mounted) return;
      _reload();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Ad settings saved.')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Unable to save AdMob settings: $error'),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Map<String, dynamic>>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(
            child: OutlinedButton(onPressed: _reload, child: const Text('Retry')),
          );
        }
        final settings = snapshot.data ?? const <String, dynamic>{};
        if (!_initialized) {
          _banner.text = (settings['banner_ad_unit_id'] ?? '').toString();
          _native.text = (settings['native_ad_unit_id'] ?? '').toString();
          _interstitial.text = (settings['interstitial_ad_unit_id'] ?? '').toString();
          _rewarded.text = (settings['rewarded_ad_unit_id'] ?? '').toString();
          _initialized = true;
        }
        final enabled = settings['ads_enabled'] == true;
        final canManage = settings['canManageSettings'] == true;
        final appId = AdBuildConfig.applicationId;
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: SwitchListTile(
                value: enabled,
                onChanged: _saving || !canManage ? null : (value) => _save(enabled: value),
                title: const Text('Enable AdMob ads'),
                subtitle: const Text('Server-side switch. Ads still require a valid release SDK configuration and user consent.'),
              ),
            ),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('AdMob placement IDs', style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 8),
                    TextField(controller: _banner,
                      readOnly: !canManage, decoration: const InputDecoration(labelText: 'Banner Ad Unit ID', hintText: 'ca-app-pub-XXXXXXXXXXXXXXXX/XXXXXXXXXX')),
                    TextField(controller: _native,
                      readOnly: !canManage, decoration: const InputDecoration(labelText: 'Native Ad Unit ID', hintText: 'Optional')),
                    TextField(controller: _interstitial,
                      readOnly: !canManage, decoration: const InputDecoration(labelText: 'Interstitial Ad Unit ID', hintText: 'Optional')),
                    TextField(controller: _rewarded,
                      readOnly: !canManage, decoration: const InputDecoration(labelText: 'Rewarded Ad Unit ID', hintText: 'Optional')),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: _saving || !canManage ? null : () => _save(),
                      icon: const Icon(Icons.save_outlined),
                      label: const Text('Save AdMob settings'),
                    ),
                    if (_saving) const Padding(padding: EdgeInsets.only(top: 12), child: LinearProgressIndicator()),
                  ],
                ),
              ),
            ),
            Card(
              child: ListTile(
                leading: const Icon(Icons.android),
                title: const Text('Native AdMob App ID in this build'),
                subtitle: Text(appId.isEmpty ? 'Not supplied to this build. Ads remain disabled in release builds.' : 'Build-time App ID: $appId'),
              ),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: Text(
                'Important: the AdMob App ID is compiled into AndroidManifest.xml and cannot be changed remotely after installation. Configure it before building the release. This panel controls the Ad Unit IDs and the remote enable/disable switch. Use production IDs only after AdMob account and consent requirements are complete.',
              ),
            ),
          ],
        );
      },
    );
  }
}

class _AuditPanel extends StatefulWidget {
  const _AuditPanel({required this.service});
  final AdminControlService service;
  @override
  State<_AuditPanel> createState() => _AuditPanelState();
}

class _AuditPanelState extends State<_AuditPanel> {
  final _search = TextEditingController();
  late Future<List<Map<String, dynamic>>> _future = widget.service.auditLogs();
  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _reload() =>
      setState(() => _future = widget.service.auditLogs(search: _search.text));

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: TextField(
            controller: _search,
            decoration: const InputDecoration(
              labelText: 'Search activity',
              prefixIcon: Icon(Icons.search),
              border: OutlineInputBorder(),
            ),
            onSubmitted: (_) => _reload(),
          ),
        ),
        Expanded(
          child: FutureBuilder<List<Map<String, dynamic>>>(
            future: _future,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snapshot.hasError) {
                return Center(
                  child: OutlinedButton(
                    onPressed: _reload,
                    child: const Text('Retry'),
                  ),
                );
              }
              final logs = snapshot.data ?? const <Map<String, dynamic>>[];
              if (logs.isEmpty) {
                return const Center(child: Text('No admin activity found.'));
              }
              return RefreshIndicator(
                onRefresh: () async => _reload(),
                child: ListView.builder(
                  itemCount: logs.length,
                  itemBuilder: (context, index) {
                    final log = logs[index];
                    return Card(
                      margin: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 5,
                      ),
                      child: ListTile(
                        title: Text('${log['action']} · ${log['model_name']}'),
                        subtitle: Text(
                          '${log['object_repr']} · ${log['created_at'] ?? ''}',
                        ),
                      ),
                    );
                  },
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
