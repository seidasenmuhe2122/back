import 'dart:async';

import 'package:flutter/material.dart';

import '../services/public_announcements_service.dart';
import 'firebase_public_announcement_screen.dart';

enum AnnouncementManagementResult { updated, deleted }

class FirebaseAnnouncementManagementScreen extends StatefulWidget {
  const FirebaseAnnouncementManagementScreen({
    super.key,
    this.api,
    this.onSessionExpired,
  });

  final AdminAnnouncementsApi? api;
  final Future<void> Function()? onSessionExpired;

  @override
  State<FirebaseAnnouncementManagementScreen> createState() =>
      _FirebaseAnnouncementManagementScreenState();
}

class _FirebaseAnnouncementManagementScreenState
    extends State<FirebaseAnnouncementManagementScreen> {
  late final AdminAnnouncementsApi _api = widget.api ?? AdminAnnouncementsApi();
  late Future<List<AdminAnnouncement>> _announcements;
  bool _isOpeningForm = false;
  String? _openingAnnouncementId;

  @override
  void initState() {
    super.initState();
    _announcements = _loadAnnouncements();
  }

  Future<List<AdminAnnouncement>> _loadAnnouncements() async {
    try {
      return await _api.fetchAnnouncements();
    } on AnnouncementApiException catch (error) {
      if (error.statusCode == 401) {
        await widget.onSessionExpired?.call();
      }
      rethrow;
    }
  }

  void _refresh() {
    final future = _loadAnnouncements();
    setState(() {
      _announcements = future;
    });
  }

  Future<void> _createAnnouncement() async {
    if (_isOpeningForm) return;
    setState(() => _isOpeningForm = true);
    final created = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => FirebasePublicAnnouncementScreen(
          api: _api,
          onSessionExpired: widget.onSessionExpired,
          closeOnSuccess: true,
        ),
      ),
    );
    if (!mounted) return;
    setState(() => _isOpeningForm = false);
    if (created == true) {
      _refresh();
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Announcement published.')));
    }
  }

  Future<void> _openAnnouncement(AdminAnnouncement announcement) async {
    if (_openingAnnouncementId != null) return;
    setState(() => _openingAnnouncementId = announcement.id);
    final result = await Navigator.of(context)
        .push<AnnouncementManagementResult>(
          MaterialPageRoute<AnnouncementManagementResult>(
            builder: (_) => FirebaseAnnouncementDetailScreen(
              announcementId: announcement.id,
              api: _api,
              onSessionExpired: widget.onSessionExpired,
            ),
          ),
        );
    if (!mounted) return;
    setState(() => _openingAnnouncementId = null);
    if (result != null) {
      _refresh();
      if (result == AnnouncementManagementResult.deleted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Announcement deleted.')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Manage announcements'),
        actions: [
          IconButton(
            tooltip: 'Refresh announcements',
            onPressed: _refresh,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _isOpeningForm ? null : _createAnnouncement,
        icon: _isOpeningForm
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.add),
        label: const Text('Create announcement'),
      ),
      body: FutureBuilder<List<AdminAnnouncement>>(
        future: _announcements,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(
              child: CircularProgressIndicator(
                key: Key('announcement-list-loading'),
              ),
            );
          }
          if (snapshot.hasError) {
            return _AnnouncementMessage(
              message: snapshot.error is AnnouncementApiException
                  ? (snapshot.error! as AnnouncementApiException).message
                  : 'Announcements could not be loaded.',
              actionLabel: 'Try again',
              onAction: _refresh,
            );
          }

          final announcements = snapshot.data ?? const <AdminAnnouncement>[];
          if (announcements.isEmpty) {
            return RefreshIndicator(
              onRefresh: () async {
                final future = _loadAnnouncements();
                setState(() => _announcements = future);
                await future;
              },
              child: ListView(
                key: const Key('announcement-list-empty'),
                physics: const AlwaysScrollableScrollPhysics(),
                children: const [
                  SizedBox(height: 180),
                  Center(child: Text('No announcements yet.')),
                ],
              ),
            );
          }

          return RefreshIndicator(
            onRefresh: () async {
              final future = _loadAnnouncements();
              setState(() => _announcements = future);
              await future;
            },
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
              physics: const AlwaysScrollableScrollPhysics(),
              itemCount: announcements.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final announcement = announcements[index];
                final publishedAt = announcement.publishedAt?.toLocal();
                return Card(
                  clipBehavior: Clip.antiAlias,
                  child: ListTile(
                    key: Key('announcement-${announcement.id}'),
                    title: Text(announcement.title),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: 6),
                        Text(
                          announcement.body,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Chip(
                              label: Text(
                                announcement.status == 'published'
                                    ? 'Published'
                                    : 'Unpublished',
                              ),
                              visualDensity: VisualDensity.compact,
                            ),
                            if (publishedAt != null)
                              Text(
                                MaterialLocalizations.of(context)
                                    .formatFullDate(publishedAt),
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                          ],
                        ),
                      ],
                    ),
                    trailing: _openingAnnouncementId == announcement.id
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.chevron_right),
                    onTap: _openingAnnouncementId == null
                        ? () => _openAnnouncement(announcement)
                        : null,
                    isThreeLine: true,
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}

class FirebaseAnnouncementDetailScreen extends StatefulWidget {
  const FirebaseAnnouncementDetailScreen({
    super.key,
    required this.announcementId,
    this.api,
    this.onSessionExpired,
  });

  final String announcementId;
  final AdminAnnouncementsApi? api;
  final Future<void> Function()? onSessionExpired;

  @override
  State<FirebaseAnnouncementDetailScreen> createState() =>
      _FirebaseAnnouncementDetailScreenState();
}

class _FirebaseAnnouncementDetailScreenState
    extends State<FirebaseAnnouncementDetailScreen> {
  late final AdminAnnouncementsApi _api = widget.api ?? AdminAnnouncementsApi();
  late Future<AdminAnnouncement> _announcement;
  bool _isDeleting = false;

  @override
  void initState() {
    super.initState();
    _announcement = _loadAnnouncement();
  }

  Future<AdminAnnouncement> _loadAnnouncement() async {
    try {
      return await _api.fetchAnnouncement(widget.announcementId);
    } on AnnouncementApiException catch (error) {
      if (error.statusCode == 401) {
        await widget.onSessionExpired?.call();
      }
      rethrow;
    }
  }

  Future<void> _edit(AdminAnnouncement announcement) async {
    final updated = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => FirebasePublicAnnouncementScreen(
          announcement: announcement,
          api: _api,
          onSessionExpired: widget.onSessionExpired,
          closeOnSuccess: true,
        ),
      ),
    );
    if (updated == true && mounted) {
      Navigator.of(context).pop(AnnouncementManagementResult.updated);
    }
  }

  Future<void> _confirmDelete(AdminAnnouncement announcement) async {
    final shouldDelete = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete announcement?'),
        content: Text(
          '“${announcement.title}” will be removed from public announcements.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: _isDeleting
                ? null
                : () => Navigator.of(context).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (shouldDelete != true || !mounted || _isDeleting) return;

    setState(() => _isDeleting = true);
    try {
      await _api.deleteAnnouncement(announcement.id);
      if (mounted) {
        Navigator.of(context).pop(AnnouncementManagementResult.deleted);
      }
    } on AnnouncementApiException catch (error) {
      if (error.statusCode == 401) {
        await widget.onSessionExpired?.call();
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.message),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    } on Exception {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('The announcement could not be deleted.'),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    } finally {
      if (mounted) setState(() => _isDeleting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Announcement details')),
      body: FutureBuilder<AdminAnnouncement>(
        future: _announcement,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(
              child: CircularProgressIndicator(
                key: Key('announcement-detail-loading'),
              ),
            );
          }
          if (snapshot.hasError) {
            return _AnnouncementMessage(
              message: snapshot.error is AnnouncementApiException
                  ? (snapshot.error! as AnnouncementApiException).message
                  : 'The announcement could not be loaded.',
              actionLabel: 'Try again',
              onAction: () =>
                  setState(() => _announcement = _loadAnnouncement()),
            );
          }
          final announcement = snapshot.data!;
          final publishedAt = announcement.publishedAt?.toLocal();
          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      announcement.title,
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                  ),
                  Chip(
                    label: Text(
                      announcement.status == 'published'
                          ? 'Published'
                          : 'Unpublished',
                    ),
                  ),
                ],
              ),
              if (publishedAt != null) ...[
                const SizedBox(height: 8),
                Text(
                  'Published ${MaterialLocalizations.of(context).formatFullDate(publishedAt)}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
              const SizedBox(height: 20),
              Text(
                announcement.body,
                style: Theme.of(context).textTheme.bodyLarge,
              ),
              if (announcement.articleId != null) ...[
                const SizedBox(height: 16),
                Text('Linked article: ${announcement.articleId}'),
              ],
              if (announcement.imageUrl != null) ...[
                const SizedBox(height: 16),
                Image.network(
                  announcement.imageUrl!,
                  height: 200,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                ),
              ],
              const SizedBox(height: 28),
              FilledButton.icon(
                key: const Key('edit-announcement'),
                onPressed: _isDeleting ? null : () => _edit(announcement),
                icon: const Icon(Icons.edit_outlined),
                label: const Text('Edit announcement'),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                key: const Key('delete-announcement'),
                onPressed: _isDeleting
                    ? null
                    : () => _confirmDelete(announcement),
                icon: _isDeleting
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.delete_outline),
                label: Text(_isDeleting ? 'Deleting…' : 'Delete announcement'),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _AnnouncementMessage extends StatelessWidget {
  const _AnnouncementMessage({
    required this.message,
    required this.actionLabel,
    required this.onAction,
  });

  final String message;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: onAction,
              icon: const Icon(Icons.refresh),
              label: Text(actionLabel),
            ),
          ],
        ),
      ),
    );
  }
}
