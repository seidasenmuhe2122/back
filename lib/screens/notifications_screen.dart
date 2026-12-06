import 'package:flutter/material.dart';

import '../services/public_announcements_service.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({
    super.key,
    this.onOpenArticle,
    this.onAnnouncementsLoaded,
    this.loadAnnouncements = PublicAnnouncementsService.fetchAnnouncements,
  });

  final ValueChanged<int>? onOpenArticle;
  final ValueChanged<List<PublicAnnouncement>>? onAnnouncementsLoaded;
  final Future<List<PublicAnnouncement>> Function() loadAnnouncements;

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  late Future<List<PublicAnnouncement>> _announcements;

  @override
  void initState() {
    super.initState();
    _announcements = _loadAnnouncements();
  }

  Future<List<PublicAnnouncement>> _loadAnnouncements() async {
    final announcements = await widget.loadAnnouncements();
    widget.onAnnouncementsLoaded?.call(announcements);
    return announcements;
  }

  Future<void> _refresh() async {
    final announcements = _loadAnnouncements();
    setState(() => _announcements = announcements);
    await announcements;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Notifications')),
      body: FutureBuilder<List<PublicAnnouncement>>(
        future: _announcements,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('Announcements could not be loaded.'),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: () {
                        setState(() => _announcements = _loadAnnouncements());
                      },
                      child: const Text('Try again'),
                    ),
                  ],
                ),
              ),
            );
          }

          final announcements = snapshot.data ?? const [];
          if (announcements.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text('No public announcements yet.'),
              ),
            );
          }

          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: announcements.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final announcement = announcements[index];
                final publishedAt = announcement.publishedAt.toLocal();
                return Card(
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (announcement.imageUrl != null)
                        Image.network(
                          announcement.imageUrl!,
                          height: 180,
                          fit: BoxFit.cover,
                          errorBuilder: (context, error, stackTrace) =>
                              const SizedBox.shrink(),
                        ),
                      ListTile(
                        title: Text(announcement.title),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const SizedBox(height: 6),
                            Text(announcement.body),
                            const SizedBox(height: 8),
                            Text(
                              '${MaterialLocalizations.of(context).formatFullDate(publishedAt)} '
                              '${MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(publishedAt))}',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                        isThreeLine: true,
                        trailing:
                            announcement.articleId != null &&
                                widget.onOpenArticle != null
                            ? const Icon(Icons.open_in_new)
                            : null,
                        onTap: announcement.articleId != null
                            ? () => widget.onOpenArticle?.call(
                                announcement.articleId!,
                              )
                            : null,
                      ),
                    ],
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
