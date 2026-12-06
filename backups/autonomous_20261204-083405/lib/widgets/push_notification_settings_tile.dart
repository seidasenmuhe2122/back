import 'dart:async';

import 'package:flutter/material.dart';

import '../services/push_notification_service.dart';

class PushNotificationSettingsTile extends StatefulWidget {
  const PushNotificationSettingsTile({super.key});

  @override
  State<PushNotificationSettingsTile> createState() =>
      _PushNotificationSettingsTileState();
}

class _PushNotificationSettingsTileState
    extends State<PushNotificationSettingsTile> {
  final PushNotificationService _service = PushNotificationService.instance;
  StreamSubscription<bool>? _configurationSubscription;
  bool _enabled = false;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _configurationSubscription = _service.configurationChanges.listen((_) {
      _loadPreference();
    });
    _loadPreference();
  }

  @override
  void dispose() {
    _configurationSubscription?.cancel();
    super.dispose();
  }

  Future<void> _loadPreference() async {
    final enabled = await _service.isEnabled;
    if (!mounted) return;
    setState(() {
      _enabled = enabled && _service.isConfigured;
      _loading = false;
    });
  }

  Future<void> _setEnabled(bool enabled) async {
    setState(() => _loading = true);
    try {
      final updated = await _service.setEnabled(enabled);
      if (!mounted) return;
      setState(() => _enabled = updated && enabled);
      if (enabled && !updated) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Notification permission was not granted.'),
          ),
        );
      }
    } on PushNotificationSetupException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.message)),
      );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final configured = _service.isConfigured;
    return SwitchListTile.adaptive(
      secondary: const Icon(Icons.notifications_active_outlined),
      title: const Text('Push notifications'),
      subtitle: Text(
        !configured
            ? 'Firebase configuration is required.'
            : _enabled
                ? 'Receive public article and announcement alerts.'
                : 'Enable public article and announcement alerts.',
      ),
      value: _enabled && configured,
      onChanged: configured && !_loading ? _setEnabled : null,
    );
  }
}
