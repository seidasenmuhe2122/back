import 'dart:async';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import 'config/app_config.dart';
import 'l10n/app_localizations.dart';
import 'screens/article_detail_screen.dart';
import 'screens/admin_login_screen.dart';
import 'screens/bookmarks_screen.dart';
import 'screens/notifications_screen.dart';
import 'screens/settings_screen.dart';
import 'services/ad_consent_service.dart';
import 'services/ad_settings_service.dart';
import 'services/article_service.dart';
import 'services/app_startup_service.dart';
import 'services/bookmark_service.dart';
import 'services/deep_link_service.dart';
import 'services/firebase_runtime.dart';
import 'services/firebase_content_repository.dart';
import 'services/font_size_service.dart';
import 'services/language_service.dart';
import 'services/public_announcements_service.dart';
import 'services/push_notification_service.dart';
import 'services/theme_preference_service.dart';
import 'services/reading_history_service.dart';
import 'services/version_update_service.dart';
import 'widgets/banner_ad_widget.dart';
import 'widgets/article_image.dart';
import 'widgets/firebase_connection_banner.dart';
import 'widgets/native_ad_widget.dart';

String _sanitizedNewsLoadError(Object error) {
  if (error is FirebaseException) {
    return 'Firebase error (${error.code})';
  }
  if (error is HttpException) {
    final statusCode = RegExp(r'\bHTTP (\d{3})\b')
        .firstMatch(error.message)
        ?.group(1);
    return statusCode == null ? 'HTTP request failed' : 'HTTP $statusCode';
  }
  if (error is SocketException) return 'network connection failed';
  if (error is TimeoutException) return 'request timed out';
  if (error is http.ClientException) return 'HTTP client request failed';
  if (error is FormatException) return 'invalid response format';
  if (error is TypeError) return 'unexpected response format';
  return 'unexpected ${error.runtimeType}';
}

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final deepLinkService = DeepLinkService();

  runApp(
    MyApp(
      deepLinkService: deepLinkService,
      canRequestAds: false,
      initialLocale: const Locale('en'),
    ),
  );
}

class MyApp extends StatefulWidget {
  const MyApp({
    super.key,
    required this.deepLinkService,
    required this.canRequestAds,
    required this.initialLocale,
    this.firebaseInitializationError,
  });

  final DeepLinkService deepLinkService;
  final bool canRequestAds;
  final Locale initialLocale;
  final String? firebaseInitializationError;

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  String? currentArticleId;
  AdSettings? _adSettings;
  late Locale _locale = widget.initialLocale;
  ThemeMode _themeMode = ThemeMode.system;
  ArticleFontSize _fontSize = FontSizeService.defaultSize;
  late bool _canRequestAds = widget.canRequestAds;
  int _adSettingsRequestSequence = 0;
  final GlobalKey<ScaffoldMessengerState> _scaffoldMessengerKey =
      GlobalKey<ScaffoldMessengerState>();
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();
  late String? _firebaseInitializationError =
      widget.firebaseInitializationError;
  late bool _firebaseInitializationPending =
      AppConfig.firebaseInitializationEnabled;
  bool _maintenanceMode = false;
  String _maintenanceMessage =
      'VEN APP is temporarily unavailable while we make improvements. Please check again soon.';
  StreamSubscription<String>? _deepLinkSubscription;
  StreamSubscription<String>? _notificationSubscription;

  @override
  void initState() {
    super.initState();
    if (_firebaseInitializationError != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _showFirebaseConnectionBanner();
      });
    }
    currentArticleId = widget.deepLinkService.consumeInitialArticleId();
    _deepLinkSubscription = widget.deepLinkService.linkStream.listen((link) {
      final uri = Uri.tryParse(link);
      final articleId = DeepLinkService.extractArticleIdFromUri(uri);
      if (articleId != null && mounted) {
        setState(() {
          currentArticleId = articleId;
        });
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_firebaseInitializationPending) {
        unawaited(_initializeFirebase());
      }
      unawaited(_loadAdSettings());
      unawaited(_loadFontSize());
      unawaited(_loadThemeMode());
      unawaited(_checkAppVersion());
      _startOptionalServices();
    });
  }

  Future<void> _initializeFirebase() async {
    try {
      await FirebaseRuntime.initialize(
        required: AppConfig.firebaseBackendEnabled,
      );
      await _loadMaintenanceStatus();
      final pushNotifications = PushNotificationService.instance;
      await pushNotifications.initialize();
      if (!mounted) return;
      await _notificationSubscription?.cancel();
      if (!mounted) return;
      _notificationSubscription = pushNotifications.articleOpens.listen((
        articleId,
      ) {
        if (!mounted) return;
        setState(() => currentArticleId = articleId);
      });
      setState(() {
        currentArticleId =
            pushNotifications.initialArticleId ?? currentArticleId;
        _firebaseInitializationError = null;
        _firebaseInitializationPending = false;
      });
    } catch (error) {
      final errorCode = _firebaseInitializationErrorCode(error);
      debugPrint('Firebase initialization failed ($errorCode).');
      if (!mounted) return;
      setState(() {
        _firebaseInitializationError = errorCode;
        _firebaseInitializationPending = false;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _showFirebaseConnectionBanner();
      });
    }
  }

  Future<void> _loadMaintenanceStatus() async {
    try {
      final snapshot = await FirebaseFirestore.instance
          .collection('appSettings')
          .doc('public')
          .get()
          .timeout(const Duration(seconds: 8));
      final data = snapshot.data() ?? const <String, dynamic>{};
      if (!mounted) return;
      setState(() {
        _maintenanceMode = data['maintenanceMode'] == true;
        final message = data['maintenanceMessage'];
        if (message is String && message.trim().isNotEmpty && message.length <= 500) {
          _maintenanceMessage = message.trim();
        }
      });
    } catch (error) {
      // Fail open if the public settings document cannot be reached; a remote
      // settings outage must not permanently lock readers out of the app.
      debugPrint('Maintenance settings unavailable (${error.runtimeType}).');
    }
  }

  void _showFirebaseConnectionBanner() {
    final messenger = _scaffoldMessengerKey.currentState;
    final errorCode = _firebaseInitializationError;
    if (messenger == null || errorCode == null) return;

    messenger.showMaterialBanner(
      FirebaseConnectionBanner(
        errorCode: errorCode,
        onRetry: _retryFirebase,
        onDismiss: messenger.hideCurrentMaterialBanner,
      ),
    );
  }

  Future<void> _retryFirebase() async {
    _scaffoldMessengerKey.currentState?.hideCurrentMaterialBanner();
    setState(() {
      _firebaseInitializationPending = true;
      _firebaseInitializationError = null;
    });
    await _initializeFirebase();
  }

  void _startOptionalServices() {
    final startup = AppStartupService(
      initializeConsent: AdConsentService.initialize,
      initializeDeepLinks: widget.deepLinkService.initialize,
      loadLocale: LanguageService.loadSavedLocale,
      onConsentInitialized: (canRequestAds) async {
        if (!mounted) return;
        setState(() => _canRequestAds = canRequestAds);
        await _loadAdSettings();
      },
      onLocaleLoaded: (locale) {
        if (!mounted) return;
        setState(() => _locale = locale);
      },
    );
    unawaited(startup.initialize());
  }

  @override
  void dispose() {
    _deepLinkSubscription?.cancel();
    _notificationSubscription?.cancel();
    super.dispose();
  }

  Future<void> _loadAdSettings() async {
    final requestId = ++_adSettingsRequestSequence;
    String? baseUrl;
    if (!AppConfig.firebaseBackendEnabled) {
      try {
        baseUrl = AppConfig.apiBaseUrlOrNull;
      } catch (error) {
        debugPrint(
          'Unable to resolve the API for optional ad settings: $error',
        );
        return;
      }
    }
    if (!AppConfig.firebaseBackendEnabled && baseUrl == null) {
      if (!mounted || requestId != _adSettingsRequestSequence) return;
      setState(() => _adSettings = const AdSettings());
      return;
    }
    try {
      if (AppConfig.firebaseBackendEnabled) {
        await FirebaseRuntime.initialize(required: true);
      }
      final settings = await AdSettingsService.fetchSettings(
        baseUrl: baseUrl,
        canRequestAds: _canRequestAds,
      );
      if (!mounted || requestId != _adSettingsRequestSequence) return;
      setState(() => _adSettings = settings);
    } catch (error) {
      debugPrint('Unable to load optional ad settings: $error');
    }
  }

  Future<void> _loadFontSize() async {
    try {
      final fontSize = await FontSizeService.load();
      if (!mounted) return;
      setState(() => _fontSize = fontSize);
    } catch (error) {
      debugPrint('Unable to load the saved font size: $error');
    }
  }

  Future<void> _loadThemeMode() async {
    try {
      final themeMode = await ThemePreferenceService.load().timeout(
        const Duration(seconds: 5),
      );
      if (!mounted) return;
      setState(() => _themeMode = themeMode);
    } catch (error) {
      debugPrint('Unable to load the saved theme: $error');
    }
  }

  Future<void> _handleThemeModeChanged(ThemeMode themeMode) async {
    setState(() => _themeMode = themeMode);
    try {
      await ThemePreferenceService.save(themeMode);
    } catch (error) {
      debugPrint('Unable to save the selected theme: $error');
      rethrow;
    }
  }

  Future<void> _checkAppVersion() async {
    String? baseUrl;
    if (!AppConfig.firebaseBackendEnabled) {
      try {
        baseUrl = AppConfig.apiBaseUrlOrNull;
      } catch (error) {
        debugPrint(
          'Unable to resolve the API for the optional version check: $error',
        );
        return;
      }
    }
    if (!AppConfig.firebaseBackendEnabled && baseUrl == null) return;

    late final AppVersionInfo versionInfo;
    try {
      if (AppConfig.firebaseBackendEnabled) {
        await FirebaseRuntime.initialize(required: true);
      }
      versionInfo = await VersionUpdateService.fetchVersionInfo(
        baseUrl: baseUrl,
      );
    } on SocketException catch (error) {
      debugPrint(
        'App version check could not resolve or reach the API: $error',
      );
      return;
    } on http.ClientException catch (error) {
      debugPrint('App version check request failed: $error');
      return;
    } on TimeoutException catch (error) {
      debugPrint('App version check timed out: $error');
      return;
    } on HttpException catch (error) {
      debugPrint('App version check returned an HTTP error: $error');
      return;
    } on FormatException catch (error) {
      debugPrint('App version check received invalid data: $error');
      return;
    } on TypeError catch (error) {
      debugPrint('App version check received an unexpected data shape: $error');
      return;
    } on FirebaseException catch (error) {
      debugPrint(
        'App version check could not initialize Firebase (${error.code}).',
      );
      return;
    }
    if (!mounted) return;

    late final PackageInfo packageInfo;
    try {
      packageInfo = await PackageInfo.fromPlatform();
    } catch (error) {
      debugPrint('Unable to check the installed app version: $error');
      return;
    }
    final currentVersion = packageInfo.version;
    final forceUpdate = VersionUpdateService.isUpdateRequired(
      currentVersion: currentVersion,
      minRequiredVersion: versionInfo.minRequiredVersion,
    );
    final updateAvailable = VersionUpdateService.isNewVersionAvailable(
      currentVersion: currentVersion,
      latestVersion: versionInfo.latestVersion,
    );

    if (forceUpdate || updateAvailable) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        showDialog(
          context: context,
          barrierDismissible: !forceUpdate,
          builder: (_) => AlertDialog(
            title: const Text('Update Available'),
            content: Text(
              forceUpdate
                  ? 'A required update is available. Please update to continue using the app.'
                  : 'A new version (${versionInfo.latestVersion}) is available. Would you like to update now?',
            ),
            actions: [
              if (!forceUpdate)
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Later'),
                ),
              TextButton(
                onPressed: () async {
                  Navigator.of(context).pop();
                  final url = versionInfo.playStoreUrl.isNotEmpty
                      ? versionInfo.playStoreUrl
                      : versionInfo.appStoreUrl;
                  if (url.isNotEmpty) {
                    await launchUrl(
                      Uri.parse(url),
                      mode: LaunchMode.externalApplication,
                    );
                  }
                },
                child: const Text('Update Now'),
              ),
            ],
          ),
        );
      });
    }
  }

  Future<void> _handleLanguageChanged(Locale locale) async {
    await LanguageService.saveLocale(locale);
    if (!mounted) return;
    setState(() {
      _locale = locale;
    });
  }

  void _handleFontSizeChanged(ArticleFontSize fontSize) {
    setState(() {
      _fontSize = fontSize;
    });
    FontSizeService.save(fontSize);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'VEN APP',
      scaffoldMessengerKey: _scaffoldMessengerKey,
      navigatorKey: _navigatorKey,
      locale: _locale,
      themeMode: _themeMode,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF2F65B9),
          brightness: Brightness.light,
        ),
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF2F65B9),
          brightness: Brightness.dark,
        ),
      ),
      supportedLocales: LanguageService.supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: _maintenanceMode && !_firebaseInitializationPending
          ? _MaintenanceScreen(
              message: _maintenanceMessage,
              onAdminAccess: () async {
                await _navigatorKey.currentState?.push(
                  MaterialPageRoute<void>(
                    builder: (_) => AdminLoginScreen(
                      baseUrl: AppConfig.adminLoginApiBaseUrl,
                    ),
                  ),
                );
                await _loadMaintenanceStatus();
              },
            )
          : currentArticleId == null
          ? MainNavigationScreen(
              adSettings: _adSettings,
              themeMode: _themeMode,
              onThemeModeChanged: _handleThemeModeChanged,
              firebaseInitializationPending: _firebaseInitializationPending,
              locale: _locale,
              fontSize: _fontSize,
              onLanguageChanged: _handleLanguageChanged,
              onFontSizeChanged: _handleFontSizeChanged,
            )
          : ArticleDetailScreen(
              articleId: currentArticleId!,
              adSettings: _adSettings,
              fontSize: _fontSize,
              onFontSizeChanged: _handleFontSizeChanged,
              onExit: () => setState(() => currentArticleId = null),
            ),
    );
  }
}

class _MaintenanceScreen extends StatelessWidget {
  const _MaintenanceScreen({required this.message, required this.onAdminAccess});

  final String message;
  final VoidCallback onAdminAccess;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.construction_rounded, size: 64, color: theme.colorScheme.primary),
                  const SizedBox(height: 20),
                  Text('VEN APP', style: theme.textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 12),
                  Text('We will be back soon', style: theme.textTheme.titleLarge, textAlign: TextAlign.center),
                  const SizedBox(height: 10),
                  Text(message, style: theme.textTheme.bodyLarge, textAlign: TextAlign.center),
                  const SizedBox(height: 24),
                  OutlinedButton.icon(
                    onPressed: onAdminAccess,
                    icon: const Icon(Icons.admin_panel_settings_outlined),
                    label: const Text('Administrator access'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class MainNavigationScreen extends StatefulWidget {
  const MainNavigationScreen({
    super.key,
    required this.adSettings,
    required this.themeMode,
    required this.onThemeModeChanged,
    required this.firebaseInitializationPending,
    required this.locale,
    required this.fontSize,
    required this.onLanguageChanged,
    required this.onFontSizeChanged,
    this.loadAnnouncements = PublicAnnouncementsService.fetchAnnouncements,
  });

  final AdSettings? adSettings;
  final ThemeMode themeMode;
  final Future<void> Function(ThemeMode) onThemeModeChanged;
  final bool firebaseInitializationPending;
  final Locale locale;
  final ArticleFontSize fontSize;
  final Future<void> Function(Locale) onLanguageChanged;
  final ValueChanged<ArticleFontSize> onFontSizeChanged;
  final Future<List<PublicAnnouncement>> Function() loadAnnouncements;

  @override
  State<MainNavigationScreen> createState() => _MainNavigationScreenState();
}

class _MainNavigationScreenState extends State<MainNavigationScreen> {
  final GlobalKey<_HomeScreenState> _homeScreenKey =
      GlobalKey<_HomeScreenState>();
  int _selectedIndex = 0;
  int _bookmarkRefreshToken = 0;

  void _openNotifications() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => NotificationsScreen(
          loadAnnouncements: widget.loadAnnouncements,
          onOpenArticle: (articleId) {
            Navigator.of(context).pop();
            _homeScreenKey.currentState?._openArticle(
              context,
              articleId.toString(),
            );
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _selectedIndex,
        children: [
          HomeScreen(
            key: _homeScreenKey,
            adSettings: widget.adSettings,
            themeMode: widget.themeMode,
            onThemeModeChanged: widget.onThemeModeChanged,
            firebaseInitializationPending: widget.firebaseInitializationPending,
            locale: widget.locale,
            fontSize: widget.fontSize,
            onLanguageChanged: widget.onLanguageChanged,
            onFontSizeChanged: widget.onFontSizeChanged,
            onOpenNotifications: _openNotifications,
          ),
          BookmarksScreen(
            refreshToken: _bookmarkRefreshToken,
            onOpenArticle: (articleId) {
              _homeScreenKey.currentState?._openArticle(context, articleId);
            },
          ),
          SettingsScreen(
            locale: widget.locale,
            fontSize: widget.fontSize,
            themeMode: widget.themeMode,
            onLanguageChanged: widget.onLanguageChanged,
            onFontSizeChanged: widget.onFontSizeChanged,
            onThemeModeChanged: widget.onThemeModeChanged,
            adSettings: widget.adSettings,
            onReturnHome: () => setState(() => _selectedIndex = 0),
            onOpenAnnouncements: _openNotifications,
          ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: (index) {
          if (index == _selectedIndex) return;
          setState(() {
            _selectedIndex = index;
            if (index == 1) _bookmarkRefreshToken++;
          });
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home),
            label: 'Home',
          ),
          NavigationDestination(
            icon: Icon(Icons.bookmark_border),
            selectedIcon: Icon(Icons.bookmark),
            label: 'Bookmark',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings),
            label: 'Settings',
          ),
        ],
      ),
    );
  }
}

String _firebaseInitializationErrorCode(Object error) =>
    error is FirebaseException ? error.code : error.runtimeType.toString();

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.adSettings,
    required this.themeMode,
    required this.onThemeModeChanged,
    this.firebaseInitializationPending = false,
    required this.locale,
    required this.fontSize,
    required this.onLanguageChanged,
    required this.onFontSizeChanged,
    this.onOpenNotifications,
  });

  final AdSettings? adSettings;
  final ThemeMode themeMode;
  final Future<void> Function(ThemeMode) onThemeModeChanged;
  final bool firebaseInitializationPending;
  final Locale locale;
  final ArticleFontSize fontSize;
  final Future<void> Function(Locale) onLanguageChanged;
  final ValueChanged<ArticleFontSize> onFontSizeChanged;
  final VoidCallback? onOpenNotifications;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const Duration _localStorageTimeout = Duration(seconds: 5);

  final TextEditingController _searchController = TextEditingController();
  final ScrollController _articleScrollController = ScrollController();
  StreamSubscription<List<ConnectivityResult>>? _connectivitySubscription;
  Timer? _searchDebounce;
  final ArticleRequestSequence _articleRequestSequence =
      ArticleRequestSequence();
  String? _activeArticleRequestKey;
  String? _lastLoadedArticleRequestKey;
  List<ReadingHistoryItem> _recentlyRead = const [];
  List<ArticleSummary> _latestArticles = const [];
  List<ArticleCategory> _categories = const [];
  FirebaseArticlePage? _firebaseArticlePage;
  Set<int> _bookmarkedIds = const <int>{};
  int? _selectedCategoryId;
  String _searchQuery = '';
  bool _isLoadingLatestArticles = true;
  bool _isLoadingMoreArticles = false;
  bool _hasLoadMoreError = false;
  bool _hasMoreArticles = false;
  bool _isLoadingCategories = true;
  bool _isOffline = false;
  bool _isServiceUnavailable = false;
  bool _isBackendNotConfigured = false;
  bool _hasArticleError = false;
  Future<void>? _launchCacheLoad;

  @override
  void initState() {
    super.initState();
    _articleScrollController.addListener(_handleArticleScroll);
    _connectivitySubscription = Connectivity().onConnectivityChanged.listen((
      result,
    ) {
      if (!mounted) return;
      _loadLatestArticles(force: true);
    });
    _loadRecentlyRead();
    _loadBookmarkIds();
    if (!widget.firebaseInitializationPending) {
      _loadCategories();
      _loadLatestArticles();
    } else {
      _isLoadingCategories = false;
      _launchCacheLoad = _loadLaunchCache();
    }
  }

  @override
  void didUpdateWidget(covariant HomeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.firebaseInitializationPending &&
        !widget.firebaseInitializationPending) {
      _loadCategories();
      unawaited(_loadLatestArticles(force: true));
    }
  }

  @override
  void dispose() {
    _articleRequestSequence.dispose();
    _searchDebounce?.cancel();
    _connectivitySubscription?.cancel();
    _searchController.dispose();
    _articleScrollController.dispose();
    super.dispose();
  }

  Future<void> _loadCategories() async {
    if (widget.firebaseInitializationPending && AppConfig.firebaseNewsEnabled) {
      return;
    }
    final baseUrl = AppConfig.apiBaseUrlOrNull;
    if (baseUrl == null && !AppConfig.firebaseNewsEnabled) {
      if (!mounted) return;
      setState(() {
        _categories = const [];
        _isLoadingCategories = false;
      });
      return;
    }

    try {
      final categories = await ArticleService.fetchCategories(baseUrl: baseUrl);
      if (!mounted) return;
      setState(() {
        _categories = categories;
        _isLoadingCategories = false;
      });
    } catch (error) {
      debugPrint(
        'News category request failed: ${_sanitizedNewsLoadError(error)}',
      );
      if (!mounted) return;
      setState(() {
        _categories = const [];
        _isLoadingCategories = false;
      });
    }
  }

  Future<void> _loadBookmarkIds() async {
    try {
      final ids = await BookmarkService.getBookmarkedIds().timeout(
        _localStorageTimeout,
      );
      if (!mounted) return;
      setState(() {
        _bookmarkedIds = ids;
      });
    } catch (error) {
      debugPrint('Unable to load saved article IDs: $error');
    }
  }

  Future<List<ArticleSummary>> _loadCachedArticles({
    required String search,
    required int? categoryId,
  }) async {
    try {
      return await ArticleService.getCachedArticles(
        search: search,
        categoryId: categoryId,
      ).timeout(_localStorageTimeout);
    } catch (error) {
      debugPrint(
        'Unable to load cached articles: ${_sanitizedNewsLoadError(error)}',
      );
      return const [];
    }
  }

  Future<void> _loadLaunchCache() async {
    final requestId = _articleRequestSequence.begin();
    final cached = await _loadCachedArticles(search: '', categoryId: null);
    if (!mounted || !_articleRequestSequence.isCurrent(requestId)) return;
    setState(() {
      _latestArticles = cached;
      _isLoadingLatestArticles = false;
    });
  }

  Future<void> _loadLatestArticles({bool force = false}) async {
    if (widget.firebaseInitializationPending && AppConfig.firebaseNewsEnabled) {
      return;
    }
    final launchCacheLoad = _launchCacheLoad;
    if (launchCacheLoad != null) {
      await launchCacheLoad;
      if (!mounted) return;
      _launchCacheLoad = null;
    }
    final search = _searchQuery.trim();
    final categoryId = _selectedCategoryId;
    final requestKey = '$search|${categoryId ?? 'all'}';
    if (!force &&
        (_activeArticleRequestKey == requestKey ||
            _lastLoadedArticleRequestKey == requestKey)) {
      return;
    }
    if (force || _lastLoadedArticleRequestKey != requestKey) {
      _firebaseArticlePage = null;
      _hasMoreArticles = false;
      _isLoadingMoreArticles = false;
      _hasLoadMoreError = false;
    }
    final requestId = _articleRequestSequence.begin();
    _activeArticleRequestKey = requestKey;
    bool isCurrentRequest() =>
        mounted && _articleRequestSequence.isCurrent(requestId);
    if (_latestArticles.isEmpty) {
      setState(() => _isLoadingLatestArticles = true);
    }

    final baseUrl = AppConfig.apiBaseUrlOrNull;
    if (baseUrl == null && !AppConfig.firebaseNewsEnabled) {
      final cached = await _loadCachedArticles(
        search: search,
        categoryId: categoryId,
      );
      if (!isCurrentRequest()) return;
      setState(() {
        _isOffline = false;
        _isServiceUnavailable = false;
        _isBackendNotConfigured = true;
        _hasArticleError = false;
        _latestArticles = cached;
        _isLoadingLatestArticles = false;
      });
      _lastLoadedArticleRequestKey = requestKey;
      _activeArticleRequestKey = null;
      return;
    }

    const firebaseBackend = AppConfig.firebaseNewsEnabled;
    if (!firebaseBackend) {
      final isConnected = await ArticleService.hasInternetConnection();
      if (!isCurrentRequest()) return;

      if (!isConnected) {
        final cached = await _loadCachedArticles(
          search: search,
          categoryId: categoryId,
        );
        if (!isCurrentRequest()) return;
        setState(() {
          _isOffline = true;
          _isServiceUnavailable = false;
          _isBackendNotConfigured = false;
          _hasArticleError = false;
          _latestArticles = cached;
          _isLoadingLatestArticles = false;
        });
        _lastLoadedArticleRequestKey = requestKey;
        _activeArticleRequestKey = null;
        return;
      }
    }

    try {
      final ArticlePage? firebasePage;
      final List<ArticleSummary> articles;
      if (firebaseBackend) {
        firebasePage = await ArticleService.fetchPublishedArticlePage(
          search: search,
          categoryId: categoryId,
        );
        articles = firebasePage.items;
      } else {
        firebasePage = null;
        articles = await ArticleService.fetchPublishedArticles(
          baseUrl: baseUrl,
          search: search,
          categoryId: categoryId,
        );
      }
      if (!isCurrentRequest()) return;
      setState(() {
        _isOffline = false;
        _isServiceUnavailable = false;
        _isBackendNotConfigured = false;
        _hasArticleError = false;
        _latestArticles = articles;
        _firebaseArticlePage = firebasePage?.firebasePage;
        _hasMoreArticles = firebasePage?.hasMore ?? false;
        _isLoadingLatestArticles = false;
        _isLoadingMoreArticles = false;
        _hasLoadMoreError = false;
      });
      _lastLoadedArticleRequestKey = requestKey;
      _activeArticleRequestKey = null;
    } catch (error) {
      if (!isCurrentRequest()) return;
      debugPrint(
        'News article request failed: ${_sanitizedNewsLoadError(error)}',
      );
      final isConnected = AppConfig.firebaseNewsEnabled
          ? true
          : await ArticleService.hasInternetConnection();
      if (!isCurrentRequest()) return;
      final cached = await _loadCachedArticles(
        search: search,
        categoryId: categoryId,
      );
      if (!isCurrentRequest()) return;
      final failure = ArticleService.classifyRequestFailure(
        error: error,
        hasConnection: isConnected,
      );
      setState(() {
        _isOffline = failure == ArticleRequestFailure.noConnection;
        _isServiceUnavailable =
            failure == ArticleRequestFailure.serviceUnavailable;
        _isBackendNotConfigured = false;
        _hasArticleError = failure == ArticleRequestFailure.requestFailed;
        _latestArticles = cached;
        _firebaseArticlePage = null;
        _hasMoreArticles = false;
        _isLoadingLatestArticles = false;
        _isLoadingMoreArticles = false;
        _hasLoadMoreError = false;
      });
      _lastLoadedArticleRequestKey = requestKey;
      _activeArticleRequestKey = null;
    }
  }

  void _handleArticleScroll() {
    if (!_articleScrollController.hasClients ||
        _articleScrollController.position.extentAfter > 500) {
      return;
    }
    unawaited(_loadMoreArticles());
  }

  Future<void> _loadMoreArticles() async {
    final cursor = _firebaseArticlePage;
    if (!AppConfig.firebaseNewsEnabled ||
        !_hasMoreArticles ||
        _isLoadingMoreArticles ||
        cursor == null) {
      return;
    }

    final search = _searchQuery.trim();
    final categoryId = _selectedCategoryId;
    final requestKey = '$search|${categoryId ?? 'all'}';
    final requestId = _articleRequestSequence.begin();
    setState(() {
      _isLoadingMoreArticles = true;
      _hasLoadMoreError = false;
    });
    try {
      final page = await ArticleService.fetchPublishedArticlePage(
        search: search,
        categoryId: categoryId,
        cursor: cursor,
      );
      if (!mounted ||
          !_articleRequestSequence.isCurrent(requestId) ||
          requestKey !=
              '${_searchQuery.trim()}|${_selectedCategoryId ?? 'all'}') {
        return;
      }
      setState(() {
        final existingIds = _latestArticles
            .map((article) => article.firebaseDocumentId ?? '${article.id}')
            .toSet();
        _latestArticles = [
          ..._latestArticles,
          ...page.items.where(
            (article) =>
                existingIds.add(article.firebaseDocumentId ?? '${article.id}'),
          ),
        ];
        _firebaseArticlePage = page.firebasePage;
        _hasMoreArticles = page.hasMore;
        _isLoadingMoreArticles = false;
        _hasLoadMoreError = false;
      });
    } catch (error) {
      if (!mounted || !_articleRequestSequence.isCurrent(requestId)) return;
      debugPrint('Unable to load more Firebase articles: $error');
      setState(() {
        _isLoadingMoreArticles = false;
        _hasLoadMoreError = true;
      });
    }
  }

  void _scheduleSearch() {
    _articleRequestSequence.invalidate();
    _activeArticleRequestKey = null;
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 300), () {
      _searchDebounce = null;
      if (mounted) _loadLatestArticles();
    });
  }

  void _submitSearch() {
    _searchDebounce?.cancel();
    _searchDebounce = null;
    _loadLatestArticles();
  }

  Future<void> _refreshArticles() async {
    await _loadCategories();
    await _loadBookmarkIds();
    await _loadLatestArticles(force: true);
  }

  Future<void> _loadRecentlyRead() async {
    try {
      final items = await ReadingHistoryService.getRecentArticles().timeout(
        _localStorageTimeout,
      );
      if (!mounted) return;
      setState(() {
        _recentlyRead = items;
      });
    } catch (error) {
      debugPrint('Unable to load recent reading history: $error');
    }
  }

  Future<void> _openArticle(BuildContext context, String articleId) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ArticleDetailScreen(
          articleId: articleId,
          adSettings: widget.adSettings,
          fontSize: widget.fontSize,
          onFontSizeChanged: widget.onFontSizeChanged,
        ),
      ),
    );
    await _loadRecentlyRead();
  }

  String? _articleDate(BuildContext context, DateTime? value) {
    if (value == null) return null;
    return MaterialLocalizations.of(context).formatMediumDate(value.toLocal());
  }

  String? _articlePublisher(ArticleSummary article) =>
      article.publisherName ?? article.authorName;

  Future<void> _toggleArticleBookmark(ArticleSummary article) async {
    if (!article.isBookmarkable) return;
    await BookmarkService.toggleBookmark(
      articleId: article.id,
      title: article.title,
      summary: article.summary,
      categoryName: article.categoryName,
      imageUrl: article.imageUrl,
      publisherName: _articlePublisher(article),
      publishedAt: article.publishedAt,
    );
    await _loadBookmarkIds();
  }

  Widget _buildArticleMeta(BuildContext context, ArticleSummary article) {
    final theme = Theme.of(context);
    final publisher = _articlePublisher(article);
    final date = _articleDate(context, article.publishedAt);
    return Wrap(
      spacing: 10,
      runSpacing: 4,
      children: [
        Text(article.categoryName, style: theme.textTheme.labelMedium),
        if (publisher != null)
          Text(publisher, style: theme.textTheme.labelMedium),
        if (date != null) Text(date, style: theme.textTheme.labelMedium),
        if (article.readTimeMinutes > 0)
          Text(
            '${article.readTimeMinutes} min read',
            style: theme.textTheme.labelMedium,
          ),
        if (article.viewsCount > 0)
          Text(
            '${article.viewsCount} views',
            style: theme.textTheme.labelMedium,
          ),
      ],
    );
  }

  Widget _buildFeaturedArticleCard(
    BuildContext context,
    ArticleSummary article,
  ) {
    final theme = Theme.of(context);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AspectRatio(
            aspectRatio: 16 / 9,
            child: Stack(
              fit: StackFit.expand,
              children: [
                ArticleImage(imageUrl: article.imageUrl, cacheWidth: 960),
                Positioned(
                  top: 8,
                  right: 8,
                  child: Material(
                    color: Colors.black54,
                    shape: const CircleBorder(),
                    child: IconButton(
                      tooltip: _bookmarkedIds.contains(article.id)
                          ? 'Remove bookmark'
                          : 'Save article',
                      color: Colors.white,
                      icon: Icon(
                        _bookmarkedIds.contains(article.id)
                            ? Icons.bookmark
                            : Icons.bookmark_border,
                      ),
                      onPressed: !article.isBookmarkable
                          ? null
                          : () => _toggleArticleBookmark(article),
                    ),
                  ),
                ),
              ],
            ),
          ),
          InkWell(
            onTap: () => _openArticle(
              context,
              article.firebaseDocumentId ?? article.id.toString(),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    article.categoryName,
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: theme.colorScheme.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    article.title,
                    style: TextStyle(
                      fontSize: FontSizeService.scale(widget.fontSize, 20),
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  if (article.summary.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      article.summary,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: FontSizeService.scale(widget.fontSize, 14),
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  _buildArticleMeta(context, article),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildArticleCard(BuildContext context, ArticleSummary article) {
    final theme = Theme.of(context);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _openArticle(
          context,
          article.firebaseDocumentId ?? article.id.toString(),
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: SizedBox(
                  width: 104,
                  height: 104,
                  child: ArticleImage(
                    imageUrl: article.imageUrl,
                    cacheWidth: 320,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      article.title,
                      style: TextStyle(
                        fontSize: FontSizeService.scale(widget.fontSize, 16),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (article.summary.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        article.summary,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: FontSizeService.scale(widget.fontSize, 12),
                        ),
                      ),
                    ],
                    const SizedBox(height: 6),
                    _buildArticleMeta(context, article),
                  ],
                ),
              ),
              IconButton(
                tooltip: _bookmarkedIds.contains(article.id)
                    ? 'Remove bookmark'
                    : 'Save article',
                visualDensity: VisualDensity.compact,
                icon: Icon(
                  _bookmarkedIds.contains(article.id)
                      ? Icons.bookmark
                      : Icons.bookmark_border,
                  color: theme.colorScheme.primary,
                ),
                onPressed: !article.isBookmarkable
                    ? null
                    : () => _toggleArticleBookmark(article),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final shouldShowAds = widget.adSettings?.adsEnabled ?? false;

    return Scaffold(
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.adSettings?.logoUrl != null) ...[
              Image.network(
                widget.adSettings!.logoUrl!,
                width: 32,
                height: 32,
                fit: BoxFit.contain,
                errorBuilder: (_, __, ___) => const SizedBox.shrink(),
              ),
              const SizedBox(width: 8),
            ],
            Text(l10n.appTitle),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Notifications',
            icon: const Icon(Icons.notifications_none_rounded),
            onPressed: widget.onOpenNotifications,
          ),
        ],
      ),
      body: Column(
        children: [
          if (_isOffline ||
              _isServiceUnavailable ||
              _isBackendNotConfigured ||
              _hasArticleError)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.red.shade50,
                border: Border.all(color: Colors.red.shade200),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  const Icon(Icons.signal_wifi_off, color: Colors.red),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _isOffline
                          ? l10n.noInternetConnection
                          : _isServiceUnavailable
                          ? l10n.serviceUnavailable
                          : _isBackendNotConfigured
                          ? l10n.backendNotConfigured
                          : l10n.articlesUnavailable,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                  TextButton(
                    onPressed: () => _loadLatestArticles(force: true),
                    child: const Text('Try Again'),
                  ),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: 'Search by article name or code...',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _searchController.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _searchController.clear();
                          setState(() {
                            _searchQuery = '';
                          });
                          _submitSearch();
                        },
                      )
                    : null,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                filled: true,
              ),
              onChanged: (value) {
                setState(() {
                  _searchQuery = value;
                });
                _scheduleSearch();
              },
              onSubmitted: (_) => _submitSearch(),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: SizedBox(
              height: 42,
              child: _isLoadingCategories
                  ? const Center(
                      child: SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    )
                  : ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: _categories.length + 1,
                      separatorBuilder: (_, __) => const SizedBox(width: 8),
                      itemBuilder: (context, index) {
                        if (index == 0) {
                          final isSelected = _selectedCategoryId == null;
                          return ChoiceChip(
                            label: const Text('All'),
                            selected: isSelected,
                            onSelected: (_) {
                              setState(() => _selectedCategoryId = null);
                              _loadLatestArticles();
                            },
                          );
                        }

                        final category = _categories[index - 1];
                        final isSelected = _selectedCategoryId == category.id;
                        return ChoiceChip(
                          label: Text(category.name),
                          selected: isSelected,
                          onSelected: (_) {
                            setState(
                              () => _selectedCategoryId = isSelected
                                  ? null
                                  : category.id,
                            );
                            _loadLatestArticles();
                          },
                        );
                      },
                    ),
            ),
          ),
          if (_recentlyRead.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Recently Read',
                    style: TextStyle(
                      fontSize: FontSizeService.scale(widget.fontSize, 18),
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 180,
                    child: ListView.builder(
                      scrollDirection: Axis.horizontal,
                      itemCount: _recentlyRead.length,
                      itemBuilder: (context, index) {
                        final item = _recentlyRead[index];
                        return Container(
                          width: 196,
                          margin: const EdgeInsets.only(right: 12),
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: Theme.of(context)
                                .colorScheme
                                .surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: InkWell(
                            onTap: () {
                              _openArticle(context, item.articleId);
                            },
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(8),
                                  child: SizedBox(
                                    height: 68,
                                    width: double.infinity,
                                    child: ArticleImage(
                                      imageUrl: item.imageUrl,
                                      cacheWidth: 360,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  item.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: FontSizeService.scale(
                                      widget.fontSize,
                                      14,
                                    ),
                                  ),
                                ),
                                if (item.publisherName != null ||
                                    item.publishedAt != null)
                                  Text(
                                    [
                                      item.publisherName,
                                      _articleDate(context, item.publishedAt),
                                    ].whereType<String>().join(' · '),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: FontSizeService.scale(
                                        widget.fontSize,
                                        11,
                                      ),
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurfaceVariant,
                                    ),
                                  ),
                                Text(
                                  '${item.readMinutes} min read',
                                  style: TextStyle(
                                    fontSize: FontSizeService.scale(
                                      widget.fontSize,
                                      12,
                                    ),
                                    color: Colors.grey,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _refreshArticles,
              child: _isLoadingLatestArticles
                  ? const Center(child: CircularProgressIndicator())
                  : _latestArticles.isEmpty
                  ? ListView(
                      children: [
                        const SizedBox(height: 120),
                        Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Text(
                              widget.firebaseInitializationPending
                                  ? 'News is loading. Please try again shortly.'
                                  : 'No articles found for this filter.',
                              style: TextStyle(
                                fontSize: FontSizeService.scale(
                                  widget.fontSize,
                                  16,
                                ),
                                color: Colors.grey,
                              ),
                            ),
                          ),
                        ),
                      ],
                    )
                  : ListView.builder(
                      controller: _articleScrollController,
                      padding: const EdgeInsets.all(16),
                      itemCount:
                          _latestArticles.length + (_hasMoreArticles ? 1 : 0),
                      itemBuilder: (context, index) {
                        if (index >= _latestArticles.length) {
                          if (_isLoadingMoreArticles) {
                            return const Padding(
                              padding: EdgeInsets.all(16),
                              child: Center(child: CircularProgressIndicator()),
                            );
                          }
                          return Center(
                            child: TextButton.icon(
                              onPressed: _loadMoreArticles,
                              icon: Icon(
                                _hasLoadMoreError
                                    ? Icons.refresh
                                    : Icons.expand_more,
                              ),
                              label: Text(
                                _hasLoadMoreError ? 'Try again' : 'Load more',
                              ),
                            ),
                          );
                        }
                        final article = _latestArticles[index];
                        final isNativeSlot = index == 2;
                        final showFeatured =
                            index == 0 &&
                            _searchQuery.trim().isEmpty &&
                            _selectedCategoryId == null;

                        return Column(
                          children: [
                            if (isNativeSlot &&
                                shouldShowAds &&
                                widget.adSettings!.nativeAdUnitId.isNotEmpty)
                              NativeAdWidget(
                                adUnitId: widget.adSettings!.nativeAdUnitId,
                              ),
                            showFeatured
                                ? _buildFeaturedArticleCard(context, article)
                                : _buildArticleCard(context, article),
                          ],
                        );
                      },
                    ),
            ),
          ),
          if (shouldShowAds && widget.adSettings!.bannerAdUnitId.isNotEmpty)
            BannerAdWidget(adUnitId: widget.adSettings!.bannerAdUnitId),
        ],
      ),
    );
  }
}
