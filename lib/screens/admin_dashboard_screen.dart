import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../config/app_config.dart';
import '../services/admin_auth_service.dart';
import '../services/admin_feedback_service.dart';
import 'firebase_content_admin_screen.dart';
import 'firebase_announcement_management_screen.dart';
import 'admin_notification_screen.dart';
import 'admin_control_center_screen.dart';

class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({
    super.key,
    required this.baseUrl,
    required this.session,
    required this.loginScreenBuilder,
    this.authService,
  });

  final String baseUrl;
  final AdminSession session;
  final WidgetBuilder loginScreenBuilder;
  final AdminAuthService? authService;

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen> {
  late final AdminAuthService _authService =
      widget.authService ?? AdminAuthService();
  late final AdminFeedbackService _feedbackService = AdminFeedbackService();
  Map<String, dynamic>? _dashboard;
  List<AdminFeedbackItem> _openFeedback = const [];
  String? _errorMessage;
  String? _feedbackErrorMessage;
  bool _isLoading = true;
  bool _isLoadingFeedback = false;
  bool _isSigningOut = false;
  bool _sessionExpired = false;
  Timer? _sessionExpiryTimer;

  @override
  void initState() {
    super.initState();
    final remaining = widget.session.expiresAt.difference(DateTime.now());
    if (remaining <= Duration.zero) {
      unawaited(_expireSession());
    } else {
      _sessionExpiryTimer = Timer(remaining, _expireSession);
    }
    unawaited(_loadDashboard());
  }

  @override
  void dispose() {
    _sessionExpiryTimer?.cancel();
    super.dispose();
  }

  Future<void> _expireSession() async {
    await _authService.expireSession();
    if (!mounted) return;
    setState(() {
      _sessionExpired = true;
      _isLoading = false;
      _dashboard = null;
      _errorMessage =
          'Your admin session has expired. Sign in again to continue.';
    });
  }

  Future<void> _loadDashboard() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _sessionExpired = false;
    });
    try {
      final dashboard = await _authService.fetchDashboard(
        baseUrl: widget.baseUrl,
      );
      if (!mounted) return;
      if (!widget.session.expiresAt.isAfter(DateTime.now())) {
        await _expireSession();
        return;
      }
      setState(() {
        _dashboard = dashboard;
        _isLoading = false;
      });
      if (AppConfig.firebaseBackendEnabled) {
        await _loadOpenFeedback();
      }
    } on AdminAuthException catch (error) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _sessionExpired = error.statusCode == 401;
        _errorMessage = error.statusCode == 403
            ? 'Your account is not authorized to view this dashboard.'
            : error.statusCode == 401
            ? 'Your admin session has expired. Sign in again to continue.'
            : error.message;
      });
    } on http.ClientException {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage = 'Unable to reach the server. Check your connection.';
      });
    } on TimeoutException {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage = 'The request timed out. Please try again.';
      });
    } on SocketException {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage = 'Unable to reach the server. Check your connection.';
      });
    } catch (error) {
      debugPrint('Admin dashboard load failed (${error.runtimeType}).');
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage = AppConfig.firebaseBackendEnabled
            ? 'Unable to verify administrator access. Check your connection and try again.'
            : 'Unable to load the dashboard. Check your connection and try again.';
      });
    }
  }

  Future<void> _loadOpenFeedback() async {
    if (!AppConfig.firebaseBackendEnabled) return;
    setState(() {
      _isLoadingFeedback = true;
      _feedbackErrorMessage = null;
    });
    try {
      final feedback = await _feedbackService.loadOpenFeedback();
      if (!mounted) return;
      setState(() {
        _openFeedback = feedback;
        _isLoadingFeedback = false;
      });
    } catch (error) {
      debugPrint('Admin feedback load failed (${error.runtimeType}).');
      if (!mounted) return;
      final message = error is http.ClientException
          ? error.message
          : error is FormatException
          ? 'The feedback server returned invalid data.'
          : 'Unable to load open feedback. Check your connection and try again.';
      setState(() {
        _isLoadingFeedback = false;
        _feedbackErrorMessage = message;
      });
    }
  }

  Future<void> _reviewFeedback(
    AdminFeedbackItem feedback,
    String status,
  ) async {
    try {
      await _feedbackService.reviewFeedback(id: feedback.id, status: status);
      if (!mounted) return;
      await _loadOpenFeedback();
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Feedback marked $status.')));
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Unable to update feedback. Please try again.'),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    }
  }

  Future<void> _signOut() async {
    setState(() => _isSigningOut = true);
    try {
      await _authService.logout(baseUrl: widget.baseUrl);
    } catch (_) {
      if (!mounted) return;
      setState(() => _isSigningOut = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text(
            'Could not confirm logout. Your admin session is saved so you can retry.',
          ),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
      return;
    }
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    Navigator.of(context).popUntil((route) => route.isFirst);
    messenger.showSnackBar(
      const SnackBar(content: Text('Admin session ended.')),
    );
  }

  Future<void> _reauthenticate() async {
    await Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(builder: widget.loginScreenBuilder),
    );
  }

  Future<void> _showAlerts() async {
    await showModalBottomSheet<void>(
      context: context,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const ListTile(
              leading: Icon(Icons.notifications_none),
              title: Text('Admin alerts'),
            ),
            ListTile(
              leading: const Icon(Icons.feedback_outlined),
              title: Text(
                '${_openFeedback.length} feedback items awaiting review',
              ),
              subtitle: const Text('Open feedback loaded from Firestore'),
              onTap: () => Navigator.of(context).pop(),
            ),
            const ListTile(
              leading: Icon(Icons.cloud_done_outlined),
              title: Text('Backend capability status'),
              subtitle: Text(
                'Application content, users, feedback, settings, analytics, '
                'and audit records are stored in Firebase Firestore. Render '
                'is reserved for trusted push-notification delivery.',
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showQuickHub() async {
    await showModalBottomSheet<void>(
      context: context,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const ListTile(
              leading: Icon(Icons.dashboard_customize_outlined),
              title: Text('Management hub'),
            ),
            ListTile(
              leading: const Icon(Icons.newspaper_outlined),
              title: const Text('Create or manage news'),
              onTap: () {
                Navigator.of(context).pop();
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => FirebaseContentAdminScreen(),
                  ),
                );
              },
            ),
            if (widget.session.role == 'superadmin')
              ListTile(
                leading: const Icon(Icons.notifications_active_outlined),
                title: const Text('Send notifications'),
                onTap: () {
                Navigator.of(context).pop();
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const AdminNotificationScreen(),
                  ),
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.manage_accounts_outlined),
              title: const Text('Open Control Center'),
              onTap: () {
                Navigator.of(context).pop();
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const AdminControlCenterScreen(),
                  ),
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.campaign_outlined),
              title: const Text('Manage announcements'),
              enabled: widget.session.role == 'superadmin',
              onTap: widget.session.role == 'superadmin'
                  ? () {
                      Navigator.of(context).pop();
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => FirebaseAnnouncementManagementScreen(
                            onSessionExpired: _reauthenticate,
                          ),
                        ),
                      );
                    }
                  : null,
            ),
          ],
        ),
      ),
    );
  }

  List<Map<String, dynamic>> get _topCategories {
    final rawCategories = _dashboard?['top_categories'];
    if (rawCategories is! List) return const [];
    return rawCategories
        .whereType<Map>()
        .map((category) => Map<String, dynamic>.from(category))
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Admin Dashboard'),
        actions: [
          IconButton(
            tooltip: 'Refresh dashboard',
            onPressed: _loadDashboard,
            icon: const Icon(Icons.refresh),
          ),
          IconButton(
            tooltip: 'Admin alerts',
            onPressed: _showAlerts,
            icon: Badge(
              isLabelVisible: _openFeedback.isNotEmpty,
              label: Text(
                _openFeedback.length > 99
                    ? '99+'
                    : _openFeedback.length.toString(),
              ),
              child: const Icon(Icons.notifications_none),
            ),
          ),
          IconButton(
            tooltip: 'Management hub',
            onPressed: _showQuickHub,
            icon: const Icon(Icons.dashboard_customize_outlined),
          ),
          if (AppConfig.firebaseBackendEnabled &&
              widget.session.role == 'superadmin')
            IconButton(
              tooltip: 'Manage announcements',
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => FirebaseAnnouncementManagementScreen(
                    onSessionExpired: _reauthenticate,
                  ),
                ),
              ),
              icon: const Icon(Icons.notifications_active_outlined),
            ),
          if (AppConfig.firebaseBackendEnabled)
            IconButton(
              tooltip: 'Manage news and categories',
              onPressed: () async {
                await Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => FirebaseContentAdminScreen(),
                  ),
                );
              },
              icon: const Icon(Icons.edit_note),
            ),
          IconButton(
            tooltip: 'Sign out',
            onPressed: _isSigningOut ? null : _signOut,
            icon: _isSigningOut
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.logout),
          ),
        ],
      ),
      body: SafeArea(
        child: _isLoading
            ? const Center(
                child: CircularProgressIndicator(
                  key: Key('admin-dashboard-loading'),
                ),
              )
            : _errorMessage != null
            ? Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 440),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _sessionExpired
                              ? Icons.lock_clock_outlined
                              : Icons.cloud_off_outlined,
                          size: 44,
                          color: theme.colorScheme.error,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          _errorMessage!,
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodyLarge,
                        ),
                        const SizedBox(height: 20),
                        if (_sessionExpired ||
                            _errorMessage!.contains('not authorized'))
                          FilledButton(
                            onPressed: _reauthenticate,
                            child: const Text('Admin Login'),
                          )
                        else
                          OutlinedButton.icon(
                            onPressed: _loadDashboard,
                            icon: const Icon(Icons.refresh),
                            label: const Text('Try Again'),
                          ),
                      ],
                    ),
                  ),
                ),
              )
            : RefreshIndicator(
                onRefresh: _loadDashboard,
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Card(
                      child: ListTile(
                        leading: const CircleAvatar(
                          child: Icon(Icons.admin_panel_settings_outlined),
                        ),
                        title: Text('Welcome, ${widget.session.username}'),
                        subtitle: Text(
                          '${widget.session.role} · Session expires ${widget.session.expiresAt.toLocal()}',
                        ),
                      ),
                    ),
                    if (AppConfig.firebaseBackendEnabled) ...[
                      const SizedBox(height: 12),
                      Card(
                        color: theme.colorScheme.surfaceContainerHighest,
                        child: const ListTile(
                          leading: Icon(Icons.info_outline),
                          title: Text('Backend capability status'),
                          subtitle: Text(
                            'Dashboard metrics, article changes, categories, tags, '
                            'images, settings, and feedback moderation use Firestore. '
                            'Render is reserved for push-notification delivery. '
                            'Firebase Storage and Cloud Functions are not used.',
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final columns = constraints.maxWidth >= 860
                            ? 4
                            : constraints.maxWidth >= 560
                            ? 2
                            : 1;
                        final metrics = [
                          _Metric(
                            'Total articles',
                            _dashboard?['total_articles'],
                            Icons.article_outlined,
                          ),
                          _Metric(
                            'Article views',
                            _dashboard?['daily_views'],
                            Icons.visibility_outlined,
                          ),
                          _Metric(
                            'Published articles',
                            _dashboard?['published_articles'],
                            Icons.public_outlined,
                          ),
                          _Metric(
                            'Draft articles',
                            _dashboard?['draft_articles'],
                            Icons.edit_document,
                          ),
                          _Metric(
                            'Pending moderation',
                            _dashboard?['pending_moderations'],
                            Icons.gavel_outlined,
                          ),
                          _Metric(
                            'Active users',
                            _dashboard?['active_users'],
                            Icons.people_outline,
                          ),
                          _Metric(
                            'New users today',
                            _dashboard?['new_users_today'],
                            Icons.person_add_outlined,
                          ),
                          _Metric(
                            'Notifications sent',
                            _dashboard?['notifications_sent'],
                            Icons.notifications_active_outlined,
                          ),
                          _Metric(
                            'Feedback received',
                            _dashboard?['feedback_received'],
                            Icons.feedback_outlined,
                          ),
                        ];
                        final aspectRatio = columns == 1
                            ? 2.4
                            : columns == 2
                            ? 1.7
                            : 1.4;
                        return GridView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: metrics.length,
                          gridDelegate:
                              SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: columns,
                                crossAxisSpacing: 12,
                                mainAxisSpacing: 12,
                                childAspectRatio: aspectRatio,
                              ),
                          itemBuilder: (context, index) {
                            final metric = metrics[index];
                            return Card(
                              child: Padding(
                                padding: const EdgeInsets.all(16),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Icon(
                                      metric.icon,
                                      color: theme.colorScheme.primary,
                                    ),
                                    FittedBox(
                                      fit: BoxFit.scaleDown,
                                      alignment: Alignment.centerLeft,
                                      child: Text(
                                        _formatMetric(metric.value),
                                        style: theme.textTheme.headlineSmall
                                            ?.copyWith(
                                              fontWeight: FontWeight.bold,
                                            ),
                                      ),
                                    ),
                                    Text(
                                      metric.label,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.bodySmall,
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        );
                      },
                    ),
                    const SizedBox(height: 20),
                    Text('Top categories', style: theme.textTheme.titleLarge),
                    const SizedBox(height: 8),
                    if (_topCategories.isEmpty)
                      const Card(
                        child: ListTile(
                          title: Text('No category metrics available.'),
                        ),
                      )
                    else
                      ..._topCategories.map(
                        (category) => Card(
                          child: ListTile(
                            leading: const Icon(Icons.category_outlined),
                            title: Text(category['name']?.toString() ?? ''),
                            trailing: Text(
                              _formatMetric(category['count']),
                              style: theme.textTheme.titleMedium,
                            ),
                          ),
                        ),
                      ),
                    if (AppConfig.firebaseBackendEnabled) ...[
                      const SizedBox(height: 20),
                      Text(
                        'Feedback review',
                        style: theme.textTheme.titleLarge,
                      ),
                      const SizedBox(height: 8),
                      if (_isLoadingFeedback)
                        const Card(
                          child: Padding(
                            padding: EdgeInsets.all(20),
                            child: Center(child: CircularProgressIndicator()),
                          ),
                        )
                      else if (_feedbackErrorMessage != null)
                        Card(
                          child: ListTile(
                            title: Text(_feedbackErrorMessage!),
                            trailing: IconButton(
                              tooltip: 'Retry feedback',
                              onPressed: _loadOpenFeedback,
                              icon: const Icon(Icons.refresh),
                            ),
                          ),
                        )
                      else if (_openFeedback.isEmpty)
                        const Card(
                          child: ListTile(title: Text('No open feedback.')),
                        )
                      else
                        ..._openFeedback.map((feedback) {
                          return Card(
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    feedback.category,
                                    style: theme.textTheme.labelLarge,
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    feedback.message,
                                    style: theme.textTheme.bodyLarge,
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    '${feedback.name} · ${feedback.email}',
                                    style: theme.textTheme.bodySmall,
                                  ),
                                  if (feedback.createdAt != null)
                                    Text(
                                      feedback.createdAt!.toLocal().toString(),
                                      style: theme.textTheme.bodySmall,
                                    ),
                                  const SizedBox(height: 8),
                                  Wrap(
                                    spacing: 8,
                                    children: [
                                      TextButton(
                                        onPressed: () => _reviewFeedback(
                                          feedback,
                                          'reviewed',
                                        ),
                                        child: const Text('Mark reviewed'),
                                      ),
                                      TextButton(
                                        onPressed: () => _reviewFeedback(
                                          feedback,
                                          'resolved',
                                        ),
                                        child: const Text('Resolve'),
                                      ),
                                      TextButton(
                                        onPressed: () => _reviewFeedback(
                                          feedback,
                                          'archived',
                                        ),
                                        child: const Text('Archive'),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          );
                        }),
                    ],
                  ],
                ),
              ),
      ),
    );
  }

  String _formatMetric(Object? value) {
    if (value == null) return 'Unavailable';
    if (value is num) return value.toString();
    if (value is String) {
      final trimmed = value.trim();
      if (trimmed.isEmpty) return 'Unavailable';
      final parsed = num.tryParse(trimmed);
      if (parsed != null) return parsed.toString();
      return 'Unavailable';
    }
    return 'Unavailable';
  }
}

class _Metric {
  const _Metric(this.label, this.value, this.icon);

  final String label;
  final Object? value;
  final IconData icon;
}
