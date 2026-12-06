import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';

class AboutVenAppScreen extends StatefulWidget {
  const AboutVenAppScreen({super.key});

  @override
  State<AboutVenAppScreen> createState() => _AboutVenAppScreenState();
}

class _AboutVenAppScreenState extends State<AboutVenAppScreen> {
  late final Future<PackageInfo> _packageInfo = PackageInfo.fromPlatform();

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('About VEN APP')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Center(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(28),
                child: Image.asset(
                  'ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-1024x1024@1x.png',
                  width: 112,
                  height: 112,
                  fit: BoxFit.cover,
                  errorBuilder: (context, error, stackTrace) => Container(
                    width: 112,
                    height: 112,
                    color: colors.primaryContainer,
                    child: Icon(
                      Icons.menu_book_rounded,
                      size: 56,
                      color: colors.primary,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'VEN APP',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.headlineSmall
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Text(
              'Discover, search, and read news at your own pace. Save articles '
              'for later and keep a local reading history.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyLarge
                  ?.copyWith(color: colors.onSurfaceVariant, height: 1.5),
            ),
            const SizedBox(height: 24),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: FutureBuilder<PackageInfo>(
                  future: _packageInfo,
                  builder: (context, snapshot) {
                    if (snapshot.hasError) {
                      return const Text('Installed version is unavailable.');
                    }
                    if (!snapshot.hasData) {
                      return const Center(
                        child: CircularProgressIndicator(strokeWidth: 2),
                      );
                    }
                    final info = snapshot.data!;
                    return Column(
                      children: [
                        _AboutDetail(label: 'Version', value: info.version),
                        const Divider(height: 24),
                        _AboutDetail(label: 'Build', value: info.buildNumber),
                      ],
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AboutDetail extends StatelessWidget {
  const _AboutDetail({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisAlignment: MainAxisAlignment.spaceBetween,
    children: [
      Text(
        label,
        style: Theme.of(context).textTheme.bodyMedium
            ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
      ),
      Text(value, style: Theme.of(context).textTheme.titleSmall),
    ],
  );
}

class ContactScreen extends StatelessWidget {
  const ContactScreen({super.key, required this.onEmailTap});

  final VoidCallback onEmailTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Contact')),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.support_agent_rounded,
                size: 44,
                color: colors.primary,
              ),
              const SizedBox(height: 18),
              Text(
                'We’re here to help',
                style: Theme.of(context).textTheme.headlineSmall
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              Text(
                'For questions or support, contact the VEN APP team.',
                style: Theme.of(context).textTheme.bodyLarge
                    ?.copyWith(color: colors.onSurfaceVariant),
              ),
              const SizedBox(height: 24),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.email_outlined),
                  title: const Text('Email support'),
                  subtitle: const SelectableText('xiosnipers12@gmail.com'),
                  trailing: const Icon(Icons.open_in_new_rounded),
                  onTap: onEmailTap,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class LegalContentScreen extends StatelessWidget {
  const LegalContentScreen({
    super.key,
    required this.title,
    required this.content,
  });

  final String title;
  final String content;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(title)),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          SelectableText(
            content
                .replaceAll(RegExp(r'<[^>]*>', multiLine: true), '\n')
                .replaceAll(RegExp(r'\n{3,}'), '\n\n')
                .trim(),
            style: Theme.of(context).textTheme.bodyLarge
                ?.copyWith(height: 1.55),
          ),
        ],
      ),
    ),
  );
}

class PrivacyPolicyScreen extends StatelessWidget {
  const PrivacyPolicyScreen({super.key});

  static const List<(String, String)> _sections = [
    (
      'Information handled by the mobile app',
      'Public reading does not require an account. The app stores language '
          'and reading-size preferences, bookmarks, and cached article '
          'content on your device. Previously recorded reading history may '
          'remain on your device, but opening articles no longer adds to it. '
          'The app requests public articles, categories, and app settings '
          'from Firebase services.',
    ),
    (
      'Firebase and administrator access',
      'Firebase Authentication is used only for authorized administrator '
          'access in the app. Firebase processes administrator sign-in '
          'credentials; the app checks trusted role claims and a matching '
          'Firestore role record. Firebase App Check is activated in Android '
          'and iOS release builds and uses device/app integrity providers.',
    ),
    (
      'Advertising and consent',
      'The Google Mobile Ads SDK and Google User Messaging Platform are '
          'included. Ads are disabled by default in release builds. If a '
          'release explicitly enables ads, Google may process ad request, '
          'device, and ad interaction information. The app applies child '
          'age treatment and a G maximum content rating to ad requests, '
          'including requests from users whose age is unknown. Consent '
          'collection and privacy options depend on the configured UMP '
          'messages and applicable requirements.',
    ),
    (
      'Permissions and sharing',
      'The app uses network access to retrieve news. Administrator content '
          'tools can open the system photo picker to select an image. On '
          'Android 13 and later and on iOS, notification permission is '
          'requested only when you enable push notifications. The app does '
          'not request location, contacts, microphone, or camera permissions. '
          'Sharing is initiated by you and hands the selected article text or '
          'link to another app.',
    ),
    (
      'Accounts and push notifications',
      'The reader has no public registration or reader sign-in. Optional '
          'push notifications use Firebase Cloud Messaging, which processes '
          'an app installation token for delivery. When enabled in Settings, '
          'the app subscribes to public article and announcement alerts. '
          'The app also shows '
          'published announcements in its notification screen. The app '
          'subscribes to the public FCM topic and does not upload a raw '
          'device token to Render.',
    ),
    (
      'Service providers and choices',
      'Google Firebase, Google Mobile Ads when enabled, and mobile platform '
          'providers process information needed to deliver and protect their '
          'services. Local app data can be removed by clearing app storage '
          'or uninstalling the app. For privacy questions or account-related '
          'requests, contact '
          'xiosnipers12@gmail.com.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Privacy Policy')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
          children: [
            Text(
              'VEN APP',
              style: Theme.of(context).textTheme.headlineSmall
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 4),
            Text(
              'Last updated November 5, 2026',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Data controller: Seid Asen Muhe, Ethiopia',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 20),
            for (final section in _sections) ...[
              Text(
                section.$1,
                style: Theme.of(context).textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              Text(
                section.$2,
                style: Theme.of(context).textTheme.bodyMedium
                    ?.copyWith(height: 1.55),
              ),
              const SizedBox(height: 18),
            ],
            const SelectableText('Contact: xiosnipers12@gmail.com'),
          ],
        ),
      ),
    );
  }
}
