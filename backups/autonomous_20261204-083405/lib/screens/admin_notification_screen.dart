import 'package:flutter/material.dart';

import '../services/admin_notification_service.dart';

class AdminNotificationScreen extends StatefulWidget {
  const AdminNotificationScreen({super.key, this.service});

  final AdminNotificationService? service;

  @override
  State<AdminNotificationScreen> createState() =>
      _AdminNotificationScreenState();
}

class _AdminNotificationScreenState extends State<AdminNotificationScreen> {
  late final AdminNotificationService _service =
      widget.service ?? AdminNotificationService();
  final _title = TextEditingController();
  final _body = TextEditingController();
  List<Map<String, dynamic>> _history = const [];
  bool _loading = true;
  bool _sending = false;
  String? _error;
  String? _pendingIdempotencyKey;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final history = await _service.history();
      if (!mounted) return;
      setState(() {
        _history = history;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      final message = error is FormatException
          ? 'The notification server returned invalid data.'
          : error is StateError
          ? error.message.toString()
          : 'Unable to load notification history. Please try again.';
      setState(() {
        _error = message;
        _loading = false;
      });
    }
  }

  Future<void> _send() async {
    if (_sending) return;
    if (_title.text.trim().isEmpty || _body.text.trim().isEmpty) {
      setState(() => _error = 'Title and message are required.');
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Send notification?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _title.text.trim(),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            Text(_body.text.trim()),
            const SizedBox(height: 12),
            const Text('Audience: all notification subscribers'),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Send'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      _pendingIdempotencyKey ??= _service.createIdempotencyKey();
      final result = await _service.send(
        title: _title.text.trim(),
        body: _body.text.trim(),
        idempotencyKey: _pendingIdempotencyKey,
      );
      if (!mounted) return;
      _pendingIdempotencyKey = null;
      _title.clear();
      _body.clear();
      await _load();
      if (!mounted) return;
      final deliveryStatus = result['delivery_status']?.toString();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(deliveryStatus == 'sending'
              ? 'Notification is already being processed.'
              : 'Notification accepted by Firebase Cloud Messaging.'),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      final message = error is FormatException
          ? 'The notification server returned invalid data.'
          : error is StateError
          ? error.message.toString()
          : 'Notification delivery failed. Please try again.';
      setState(() => _error = message);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextField(
              controller: _title,
              decoration: const InputDecoration(labelText: 'Title'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _body,
              minLines: 3,
              maxLines: 6,
              decoration: const InputDecoration(labelText: 'Message'),
            ),
            const SizedBox(height: 12),
            const Text('Audience: all notification subscribers'),
            const SizedBox(height: 12),
            if (_error != null)
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _sending ? null : _send,
              icon: _sending
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.send),
              label: const Text('Send notification'),
            ),
            const SizedBox(height: 24),
            Text('History', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            if (_loading)
              const Center(child: CircularProgressIndicator())
            else if (_history.isEmpty)
              const Card(
                child: ListTile(title: Text('No notification history.')),
              )
            else
              ..._history.map(
                (item) => Card(
                  child: ListTile(
                    title: Text(item['title']?.toString() ?? ''),
                    subtitle: Text(
                      '${item['delivery_status'] ?? 'pending'} · '
                      '${item['sent_at'] ?? item['created_at'] ?? ''}',
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
