import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config/app_config.dart';
import '../l10n/app_localizations.dart';
import '../services/ad_consent_service.dart';
import '../services/ad_settings_service.dart';
import '../services/font_size_service.dart';
import '../services/language_service.dart';
import '../widgets/push_notification_settings_tile.dart';
import 'admin_login_screen.dart';
import 'settings_detail_screens.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({
    super.key,
    required this.locale,
    required this.fontSize,
    required this.themeMode,
    required this.onLanguageChanged,
    required this.onFontSizeChanged,
    required this.onThemeModeChanged,
    this.adSettings,
    this.onReturnHome,
    this.onOpenAnnouncements,
  });

  final Locale locale;
  final ArticleFontSize fontSize;
  final ThemeMode themeMode;
  final Future<void> Function(Locale) onLanguageChanged;
  final ValueChanged<ArticleFontSize> onFontSizeChanged;
  final Future<void> Function(ThemeMode) onThemeModeChanged;
  final AdSettings? adSettings;
  final VoidCallback? onReturnHome;
  final VoidCallback? onOpenAnnouncements;

  static const String _supportEmail = 'xiosnipers12@gmail.com';

  bool get _hasPublishedTerms {
    final text = _plainText(adSettings?.termsContent ?? '');
    return text.isNotEmpty &&
        text.toLowerCase() != 'terms and conditions content.';
  }

  static String _plainText(String value) => value
      .replaceAll(RegExp(r'<[^>]*>', multiLine: true), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  Future<void> _openPrivacyPolicy(BuildContext context) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const PrivacyPolicyScreen()),
    );
  }

  Future<void> _openContact(BuildContext context) async {
    final uri = Uri(scheme: 'mailto', path: _supportEmail);
    try {
      if (await launchUrl(uri)) return;
      if (!context.mounted) return;
      _showMessage(context, 'No email app is available on this device.');
    } on PlatformException catch (error) {
      if (!context.mounted) return;
      _showMessage(
        context,
        'Unable to open email: ${error.message ?? error.code}',
      );
    }
  }

  Future<void> _changeTheme(BuildContext context, ThemeMode mode) async {
    try {
      await onThemeModeChanged(mode);
    } catch (error) {
      if (!context.mounted) return;
      _showMessage(context, 'Unable to save the theme preference: $error');
    }
  }

  void _showMessage(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: Text(l10n.settingsTitle)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
          children: [
            Text(
              'Make VEN APP yours',
              style: Theme.of(context).textTheme.bodyLarge
                  ?.copyWith(color: colors.onSurfaceVariant),
            ),
            const SizedBox(height: 24),
            const _SectionHeading(title: 'APPEARANCE'),
            const SizedBox(height: 12),
            LayoutBuilder(
              builder: (context, constraints) {
                final itemWidth = (constraints.maxWidth - 16) / 3;
                return Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _ThemeOption(
                      width: itemWidth,
                      mode: ThemeMode.light,
                      selectedMode: themeMode,
                      icon: Icons.light_mode_outlined,
                      label: 'Light',
                      onTap: () => _changeTheme(context, ThemeMode.light),
                    ),
                    _ThemeOption(
                      width: itemWidth,
                      mode: ThemeMode.dark,
                      selectedMode: themeMode,
                      icon: Icons.dark_mode_outlined,
                      label: 'Dark',
                      onTap: () => _changeTheme(context, ThemeMode.dark),
                    ),
                    _ThemeOption(
                      width: itemWidth,
                      mode: ThemeMode.system,
                      selectedMode: themeMode,
                      icon: Icons.brightness_auto_outlined,
                      label: 'System',
                      onTap: () => _changeTheme(context, ThemeMode.system),
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: 28),
            const _SectionHeading(title: 'GENERAL'),
            const SizedBox(height: 8),
            _SettingsCard(
              children: [
                _SettingsTile(
                  icon: Icons.home_outlined,
                  title: 'Home',
                  subtitle: 'Return to public browsing',
                  onTap: () {
                    if (onReturnHome != null) {
                      onReturnHome!();
                    } else {
                      Navigator.of(context).popUntil((route) => route.isFirst);
                    }
                  },
                ),
                const _TileDivider(),
                _SettingsTile(
                  icon: Icons.notifications_none_rounded,
                  title: 'Notifications',
                  subtitle: 'View published announcements',
                  onTap: onOpenAnnouncements,
                ),
                const _TileDivider(),
                const PushNotificationSettingsTile(),
                const _TileDivider(),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  child: DropdownButtonFormField<Locale>(
                    initialValue: locale,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: l10n.language,
                      prefixIcon: const Icon(Icons.language),
                      border: InputBorder.none,
                    ),
                    items: LanguageService.supportedLocales.map((value) {
                      return DropdownMenuItem<Locale>(
                        value: value,
                        child: Text(LanguageService.localeLabel(value)),
                      );
                    }).toList(),
                    onChanged: (value) async {
                      if (value == null) return;
                      try {
                        await onLanguageChanged(value);
                      } catch (error) {
                        if (context.mounted) {
                          _showMessage(
                            context,
                            'Unable to save language: $error',
                          );
                        }
                      }
                    },
                  ),
                ),
                const _TileDivider(),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  child: DropdownButtonFormField<ArticleFontSize>(
                    initialValue: fontSize,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Reading size',
                      prefixIcon: Icon(Icons.text_fields_rounded),
                      border: InputBorder.none,
                    ),
                    items: ArticleFontSize.values.map((value) {
                      return DropdownMenuItem<ArticleFontSize>(
                        value: value,
                        child: Text(value.label),
                      );
                    }).toList(),
                    onChanged: (value) {
                      if (value != null) onFontSizeChanged(value);
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 28),
            const _SectionHeading(title: 'SUPPORT'),
            const SizedBox(height: 8),
            _SettingsCard(
              children: [
                _SettingsTile(
                  icon: Icons.auto_awesome_outlined,
                  title: 'About VEN APP',
                  subtitle: 'App information and version',
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const AboutVenAppScreen(),
                    ),
                  ),
                ),
                const _TileDivider(),
                _SettingsTile(
                  icon: Icons.mail_outline_rounded,
                  title: 'Contact',
                  subtitle: _supportEmail,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => ContactScreen(
                        onEmailTap: () => _openContact(context),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 28),
            const _SectionHeading(title: 'PRIVACY & LEGAL'),
            const SizedBox(height: 8),
            _SettingsCard(
              children: [
                _SettingsTile(
                  icon: Icons.privacy_tip_outlined,
                  title: 'Privacy Policy',
                  subtitle: 'How VEN APP handles information',
                  onTap: () => _openPrivacyPolicy(context),
                ),
                const _TileDivider(),
                _SettingsTile(
                  icon: Icons.description_outlined,
                  title: 'Terms of Service',
                  subtitle: _hasPublishedTerms
                      ? 'Read the published terms'
                      : 'No terms text is available in this app',
                  enabled: _hasPublishedTerms,
                  onTap: _hasPublishedTerms
                      ? () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => LegalContentScreen(
                              title: 'Terms of Service',
                              content: adSettings!.termsContent,
                            ),
                          ),
                        )
                      : null,
                ),
                const _TileDivider(),
                FutureBuilder<bool>(
                  future: AdConsentService.privacyOptionsRequired(),
                  builder: (context, snapshot) {
                    if (snapshot.data != true) {
                      return const SizedBox.shrink();
                    }
                    return _SettingsTile(
                      icon: Icons.tune_rounded,
                      title: 'Privacy options',
                      subtitle: 'Review or change consent choices',
                      onTap: () async {
                        final error =
                            await AdConsentService.showPrivacyOptions();
                        if (error != null && context.mounted) {
                          _showMessage(
                            context,
                            'Unable to open privacy options: $error',
                          );
                        }
                      },
                    );
                  },
                ),
              ],
            ),
            const SizedBox(height: 28),
            const _SectionHeading(title: 'ADMIN ACCESS'),
            const SizedBox(height: 8),
            _SettingsCard(
              children: [
                _SettingsTile(
                  icon: Icons.admin_panel_settings_outlined,
                  title: 'Administrator sign-in',
                  subtitle: 'For authorized VEN APP administrators',
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => AdminLoginScreen(
                        baseUrl: AppConfig.adminLoginApiBaseUrl,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionHeading extends StatelessWidget {
  const _SectionHeading({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) => Text(
    title,
    style: Theme.of(context).textTheme.labelLarge?.copyWith(
      color: Theme.of(context).colorScheme.primary,
      fontWeight: FontWeight.w700,
      letterSpacing: 1.2,
    ),
  );
}

class _SettingsCard extends StatelessWidget {
  const _SettingsCard({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Card(
    clipBehavior: Clip.antiAlias,
    margin: EdgeInsets.zero,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    child: Column(mainAxisSize: MainAxisSize.min, children: children),
  );
}

class _TileDivider extends StatelessWidget {
  const _TileDivider();

  @override
  Widget build(BuildContext context) => const Divider(height: 1, indent: 56);
}

class _SettingsTile extends StatelessWidget {
  const _SettingsTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.enabled = true,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;
  final bool enabled;

  @override
  Widget build(BuildContext context) => ListTile(
    minVerticalPadding: 12,
    leading: Icon(icon),
    title: Text(title),
    subtitle: Text(subtitle),
    enabled: enabled,
    onTap: onTap,
  );
}

class _ThemeOption extends StatelessWidget {
  const _ThemeOption({
    required this.width,
    required this.mode,
    required this.selectedMode,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final double width;
  final ThemeMode mode;
  final ThemeMode selectedMode;
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final selected = mode == selectedMode;
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      label: '$label theme',
      child: SizedBox(
        width: width,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          decoration: BoxDecoration(
            color: selected ? colors.primaryContainer : colors.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: selected ? colors.primary : colors.outlineVariant,
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: onTap,
              child: SizedBox(
                height: 82,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      icon,
                      color: selected ? colors.primary : colors.onSurface,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        fontWeight: selected
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color: selected ? colors.primary : colors.onSurface,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
