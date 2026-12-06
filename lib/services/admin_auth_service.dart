import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import '../config/app_config.dart';
import 'api_response.dart';
import 'firebase_runtime.dart';

class AdminAuthException implements Exception {
  const AdminAuthException(
    this.message,
    this.statusCode, {
    this.requiresEmailVerification = false,
  });

  final String message;
  final int statusCode;
  final bool requiresEmailVerification;

  @override
  String toString() => message;
}

abstract interface class AdminTokenStore {
  Future<String?> read();
  Future<void> write(String token);
  Future<void> delete();
}

class SecureAdminTokenStore implements AdminTokenStore {
  SecureAdminTokenStore({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  static const String _tokenKey = 'admin_auth_token';
  final FlutterSecureStorage _storage;

  @override
  Future<String?> read() => _storage.read(key: _tokenKey);

  @override
  Future<void> write(String token) =>
      _storage.write(key: _tokenKey, value: token);

  @override
  Future<void> delete() => _storage.delete(key: _tokenKey);
}

class AdminSession {
  const AdminSession({
    required this.username,
    required this.role,
    required this.expiresAt,
  });

  final String username;
  final String role;
  final DateTime expiresAt;
}

class AdminFirebaseToken {
  const AdminFirebaseToken({required this.claims, required this.expiresAt});

  final Map<String, dynamic>? claims;
  final DateTime? expiresAt;
}

abstract interface class AdminFirebaseIdentity {
  String get uid;
  String? get email;
  String? get displayName;
  Future<void> reload();
  Future<void> sendEmailVerification();
  Future<AdminFirebaseToken> getToken({required bool forceRefresh});
}

abstract interface class AdminFirebaseIdentityProvider {
  AdminFirebaseIdentity? get currentIdentity;
  Future<AdminFirebaseIdentity> signIn({
    required String email,
    required String password,
  });
  Future<void> signOut();
}

abstract interface class AdminRoleRepository {
  Future<String?> roleForUid(String uid);
}

class FirebaseAdminAuthGateway {
  FirebaseAdminAuthGateway({
    AdminFirebaseIdentityProvider? identityProvider,
    AdminRoleRepository? roleRepository,
    this.initializeFirebase,
    this.emulatorMode,
  }) : _injectedIdentityProvider = identityProvider,
       _injectedRoleRepository = roleRepository;

  static const Set<String> _authorizedRoles = {'superadmin', 'editor'};
  final AdminFirebaseIdentityProvider? _injectedIdentityProvider;
  final AdminRoleRepository? _injectedRoleRepository;
  final Future<void> Function()? initializeFirebase;
  final bool? emulatorMode;
  late final Future<void> Function() _initialize =
      initializeFirebase ?? () => FirebaseRuntime.initialize(required: true);
  late final AdminFirebaseIdentityProvider _identityProvider =
      _injectedIdentityProvider ?? _FirebaseAdminIdentityProvider();
  late final AdminRoleRepository _roleRepository =
      _injectedRoleRepository ?? _FirestoreAdminRoleRepository();

  Future<AdminSession> signIn({
    required String email,
    required String password,
  }) async {
    try {
      await _initialize();
    } on FirebaseException catch (error) {
      _logFirebaseFailure('Firebase initialization', error);
      throw const AdminAuthException(
        'Unable to reach Firebase Authentication. Check the connection and try again.',
        503,
      );
    }

    final AdminFirebaseIdentity identity;
    try {
      identity = await _identityProvider.signIn(
        email: email.trim(),
        password: password,
      );
    } on FirebaseAuthException catch (error) {
      _logFirebaseFailure('email/password sign-in', error);
      throw _authenticationFailure(error);
    } on FirebaseException catch (error) {
      _logFirebaseFailure('email/password sign-in', error);
      throw const AdminAuthException(
        'Unable to reach Firebase Authentication. Check the connection and try again.',
        503,
      );
    }

    if (identity.email?.trim().toLowerCase() != email.trim().toLowerCase()) {
      await _identityProvider.signOut();
      throw const AdminAuthException(
        'The authenticated account does not match the entered email address.',
        403,
      );
    }
    return _authorizedSession(identity, signOutOnDenial: true);
  }

  Future<AdminSession> currentSession() async {
    try {
      await _initialize();
    } on FirebaseException catch (error) {
      _logFirebaseFailure('Firebase initialization', error);
      throw const AdminAuthException(
        'Unable to verify administrator access. Check the connection and try again.',
        503,
      );
    }

    final identity = _identityProvider.currentIdentity;
    if (identity == null) {
      throw const AdminAuthException(
        'Your admin session has expired. Please sign in again.',
        401,
      );
    }
    return _authorizedSession(identity);
  }

  Future<bool> resendEmailVerification() async {
    try {
      await _initialize();
      final identity = _identityProvider.currentIdentity;
      if (identity == null) {
        throw const AdminAuthException(
          'Your session has expired. Sign in again to continue.',
          401,
        );
      }
      await identity.reload();
      final token = await identity.getToken(forceRefresh: true);
      if (token.claims?['email_verified'] == true) return false;
      await identity.sendEmailVerification();
      return true;
    } on AdminAuthException {
      rethrow;
    } on FirebaseAuthException catch (error) {
      throw _authenticationFailure(error);
    } on FirebaseException {
      throw const AdminAuthException(
        'Unable to send a verification email. Check your connection and try again.',
        503,
      );
    }
  }

  Future<bool> refreshEmailVerificationStatus() async {
    try {
      await _initialize();
      final identity = _identityProvider.currentIdentity;
      if (identity == null) {
        throw const AdminAuthException(
          'Your session has expired. Sign in again to continue.',
          401,
        );
      }
      await identity.reload();
      final token = await identity.getToken(forceRefresh: true);
      return token.claims?['email_verified'] == true;
    } on AdminAuthException {
      rethrow;
    } on FirebaseAuthException catch (error) {
      throw _authenticationFailure(error);
    } on FirebaseException {
      throw const AdminAuthException(
        'Unable to check email verification. Check your connection and try again.',
        503,
      );
    }
  }

  Future<void> signOut() => _identityProvider.signOut();

  Future<AdminSession> _authorizedSession(
    AdminFirebaseIdentity identity, {
    bool signOutOnDenial = false,
  }) async {
    try {
      await identity.reload();
    } on FirebaseAuthException catch (error) {
      _logFirebaseFailure('user reload', error);
      if (signOutOnDenial) await _identityProvider.signOut();
      throw _authenticationFailure(error);
    }

    final AdminFirebaseToken token;
    try {
      token = await identity.getToken(forceRefresh: true);
    } on FirebaseAuthException catch (error) {
      _logFirebaseFailure('forced ID token refresh', error);
      if (signOutOnDenial) await _identityProvider.signOut();
      throw _authenticationFailure(error);
    }
    if (token.claims?['email_verified'] != true) {
      throw const AdminAuthException(
        'Verify your email address before accessing the Admin Dashboard.',
        403,
        requiresEmailVerification: true,
      );
    }
    final role = token.claims?['role'];
    final String? roleDocument;
    try {
      roleDocument = await _roleRepository.roleForUid(identity.uid);
    } on FirebaseException catch (error) {
      _logFirebaseFailure('Firestore admin role read', error);
      if (signOutOnDenial) await _identityProvider.signOut();
      throw const AdminAuthException(
        'Unable to verify administrator access. Check the connection and try again.',
        503,
      );
    }
    if (role is! String ||
        !_authorizedRoles.contains(role) ||
        roleDocument != role) {
      if (signOutOnDenial) await _identityProvider.signOut();
      throw const AdminAuthException(
        'This account is not authorized to access the Admin Dashboard.',
        403,
      );
    }
    final expiresAt = token.expiresAt;
    if (expiresAt == null || !expiresAt.isAfter(DateTime.now())) {
      if (signOutOnDenial) await _identityProvider.signOut();
      throw const AdminAuthException(
        'Your admin session has expired. Please sign in again.',
        401,
      );
    }
    final displayName = identity.displayName?.trim();
    return AdminSession(
      username: displayName != null && displayName.isNotEmpty
          ? displayName
          : identity.email ?? identity.uid,
      role: role,
      expiresAt: expiresAt,
    );
  }

  void _logFirebaseFailure(String stage, FirebaseException error) {
    if (!kDebugMode) return;
    debugPrint(
      'Admin authentication failed during $stage '
      '(code=${error.code}, message=${error.message ?? '<none>'}).',
    );
  }

  AdminAuthException _authenticationFailure(FirebaseAuthException error) {
    switch (error.code) {
      case 'user-not-found':
      case 'wrong-password':
      case 'invalid-credential':
      case 'invalid-email':
        return const AdminAuthException('Invalid email or password.', 401);
      case 'too-many-requests':
        return const AdminAuthException(
          'Too many sign-in attempts. Please wait and try again.',
          429,
        );
      case 'user-disabled':
        return const AdminAuthException(
          'This account is disabled. Contact support.',
          403,
        );
      case 'user-token-expired':
      case 'invalid-user-token':
        return const AdminAuthException(
          'Your Firebase session has expired. Sign in again to continue.',
          401,
        );
      case 'operation-not-allowed':
        return const AdminAuthException(
          'Email and password sign-in is not enabled for this Firebase project.',
          503,
        );
      case 'network-request-failed':
        return AdminAuthException(
          (emulatorMode ?? AppConfig.firebaseEmulatorsEnabled)
              ? 'The Firebase Auth Emulator is unavailable. Check that it is running and reachable.'
              : 'Unable to reach Firebase Authentication. Check your connection and try again.',
          503,
        );
      default:
        return const AdminAuthException(
          'Firebase Authentication is temporarily unavailable. Please try again.',
          503,
        );
    }
  }
}

class _FirebaseAdminIdentityProvider implements AdminFirebaseIdentityProvider {
  final FirebaseAuth _auth = FirebaseAuth.instance;

  @override
  AdminFirebaseIdentity? get currentIdentity {
    final user = _auth.currentUser;
    return user == null ? null : _FirebaseAdminIdentity(user);
  }

  @override
  Future<AdminFirebaseIdentity> signIn({
    required String email,
    required String password,
  }) async {
    final credential = await _auth.signInWithEmailAndPassword(
      email: email,
      password: password,
    );
    final user = credential.user;
    if (user == null) {
      throw const AdminAuthException(
        'Firebase sign-in did not return a user.',
        503,
      );
    }
    return _FirebaseAdminIdentity(user);
  }

  @override
  Future<void> signOut() => _auth.signOut();
}

class _FirebaseAdminIdentity implements AdminFirebaseIdentity {
  const _FirebaseAdminIdentity(this._user);

  final User _user;

  @override
  String get uid => _user.uid;

  @override
  String? get email => _user.email;

  @override
  String? get displayName => _user.displayName;

  @override
  Future<void> reload() => _user.reload();

  @override
  Future<void> sendEmailVerification() => _user.sendEmailVerification();

  @override
  Future<AdminFirebaseToken> getToken({required bool forceRefresh}) async {
    final token = await _user.getIdTokenResult(forceRefresh);
    return AdminFirebaseToken(
      claims: token.claims,
      expiresAt: token.expirationTime,
    );
  }
}

class _FirestoreAdminRoleRepository implements AdminRoleRepository {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  @override
  Future<String?> roleForUid(String uid) async {
    final document = await _firestore.collection('adminRoles').doc(uid).get();
    final data = document.data();
    if (data == null || data['active'] == false) return null;
    final role = data['role'];
    return role is String ? role : null;
  }
}

class AdminAuthService {
  AdminAuthService({
    AdminTokenStore? tokenStore,
    this.client,
    FirebaseAdminAuthGateway? firebaseGateway,
    bool? firebaseBackendEnabled,
    this.firebaseIdTokenProvider,
  }) : _tokenStore = tokenStore ?? SecureAdminTokenStore(),
       _injectedFirebaseGateway = firebaseGateway,
       _firebaseBackendEnabled =
           firebaseBackendEnabled ?? AppConfig.firebaseBackendEnabled;

  static const Duration _requestTimeout = Duration(seconds: 15);
  static const Set<String> _authorizedRoles = {'superadmin', 'editor'};

  final AdminTokenStore _tokenStore;
  final http.Client? client;
  final Future<String?> Function()? firebaseIdTokenProvider;
  final bool _firebaseBackendEnabled;
  final FirebaseAdminAuthGateway? _injectedFirebaseGateway;
  late final FirebaseAdminAuthGateway _firebaseGateway =
      _injectedFirebaseGateway ?? FirebaseAdminAuthGateway();

  Future<AdminSession> login({
    required String identifier,
    required String password,
    required String baseUrl,
  }) async {
    if (_firebaseBackendEnabled) {
      return _firebaseGateway.signIn(
        email: identifier.trim(),
        password: password,
      );
    }

    await _tokenStore.delete();
    final uri = AppConfig.apiUri('api/admin/login/', baseUrl: baseUrl);
    final request = client == null
        ? http.post(
            uri,
            headers: const {
              'Accept': 'application/json',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({'username': identifier, 'password': password}),
          )
        : client!.post(
            uri,
            headers: const {
              'Accept': 'application/json',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({'username': identifier, 'password': password}),
          );
    final response = await request.timeout(_requestTimeout);
    final payload = _decodeResponse(response);
    if (response.statusCode != 200) {
      throw AdminAuthException(_responseMessage(), response.statusCode);
    }

    final token = payload['token'];
    final username = payload['username'];
    final role = payload['role'];
    final expiresAt = DateTime.tryParse(
      payload['expires_at']?.toString() ?? '',
    );
    if (token is! String ||
        token.isEmpty ||
        username is! String ||
        role is! String ||
        !_authorizedRoles.contains(role) ||
        expiresAt == null) {
      throw const AdminAuthException(
        'The server returned an invalid admin session.',
        502,
      );
    }

    await _tokenStore.write(token);
    return AdminSession(username: username, role: role, expiresAt: expiresAt);
  }

  Future<Map<String, dynamic>> fetchDashboard({required String baseUrl}) async {
    if (_firebaseBackendEnabled) {
      final String? idToken;
      try {
        final tokenProvider = firebaseIdTokenProvider;
        idToken = tokenProvider == null
            ? await FirebaseAuth.instance.currentUser?.getIdToken(true)
            : await tokenProvider();
      } on FirebaseAuthException catch (error) {
        if ({
          'user-token-expired',
          'invalid-user-token',
          'user-disabled',
        }.contains(error.code)) {
          throw const AdminAuthException(
            'Your admin session has expired. Sign in again.',
            401,
          );
        }
        throw const AdminAuthException(
          'Unable to verify your Firebase admin session.',
          503,
        );
      }
      if (idToken == null || idToken.trim().isEmpty) {
        throw const AdminAuthException(
          'Your admin session has expired. Sign in again.',
          401,
        );
      }

      // Dashboard metrics are read directly from Firestore. Render is not
      // involved in application data or dashboard queries.
      try {
        final firestore = FirebaseFirestore.instance;
        final now = DateTime.now();
        final dayStart = DateTime(now.year, now.month, now.day);
        final articles = firestore.collection('news');
        final users = firestore.collection('users');
        final feedback = firestore.collection('feedback');
        final events = firestore.collection('analyticsEvents')
            .where('createdAt', isGreaterThanOrEqualTo: Timestamp.fromDate(dayStart));
        final notifications = firestore.collection('adminNotifications');
        final categories = firestore.collection('categories');
        final counts = await Future.wait([
          articles.count().get(),
          articles.where('status', isEqualTo: 'published').count().get(),
          articles.where('status', isEqualTo: 'draft').count().get(),
          users.count().get(),
          users.where('isActive', isEqualTo: false).count().get(),
          users.where('createdAt', isGreaterThanOrEqualTo: Timestamp.fromDate(dayStart)).count().get(),
          feedback.count().get(),
          feedback.where('status', isEqualTo: 'open').count().get(),
          events.where('event', isEqualTo: 'article_view').count().get(),
          notifications.where('status', isEqualTo: 'sent').count().get(),
          categories.count().get(),
        ]);
        final articleSample = await articles.where('status', isEqualTo: 'published').limit(1000).get();
        final categoryCounts = <String, int>{};
        for (final article in articleSample.docs) {
          final category = (article.data()['categoryName'] ?? 'General').toString();
          categoryCounts[category] = (categoryCounts[category] ?? 0) + 1;
        }
        final topCategories = categoryCounts.entries.toList()
          ..sort((a, b) => b.value.compareTo(a.value));
        return {
          'total_articles': counts[0].count ?? 0,
          'published_articles': counts[1].count ?? 0,
          'draft_articles': counts[2].count ?? 0,
          'active_users': (counts[3].count ?? 0) - (counts[4].count ?? 0),
          'new_users_today': counts[5].count ?? 0,
          'daily_views': counts[8].count ?? 0,
          'notifications_sent': counts[9].count ?? 0,
          'feedback_received': counts[6].count ?? 0,
          'pending_moderations': counts[7].count ?? 0,
          'categories_count': counts[10].count ?? 0,
          'top_categories': topCategories.take(5).map((e) => {'category__name': e.key, 'total': e.value}).toList(),
        };
      } on FirebaseException catch (error) {
        debugPrint('Firestore dashboard query failed: ${error.code}');
        throw AdminAuthException(
          'Unable to load dashboard data from Firebase (${error.code}).',
          503,
        );
      }
    }

    final token = await _tokenStore.read();
    if (token == null || token.isEmpty) {
      throw const AdminAuthException(
        'Your admin session has expired. Please sign in again.',
        401,
      );
    }
    final uri = AppConfig.apiUri('api/admin/dashboard/', baseUrl: baseUrl);
    final headers = _headersWithToken(token);
    final request = client == null
        ? http.get(uri, headers: headers)
        : client!.get(uri, headers: headers);
    final response = await request.timeout(_requestTimeout);
    if (response.statusCode == 401 || response.statusCode == 403) {
      await _tokenStore.delete();
    }
    if (response.statusCode != 200) {
      throw AdminAuthException(
        ApiResponse.failureMessage(
          response,
          fallback: 'Unable to load the dashboard.',
        ),
        response.statusCode,
      );
    }
    final decoded = ApiResponse.decodeJson(response, service: 'Dashboard');
    if (decoded is Map) return Map<String, dynamic>.from(decoded);
    throw const AdminAuthException(
      'The dashboard service returned invalid data.',
      502,
    );
  }

  Future<void> logout({required String baseUrl}) async {
    if (_firebaseBackendEnabled) {
      await _firebaseGateway.signOut();
      await _tokenStore.delete();
      return;
    }

    final token = await _tokenStore.read();
    if (token == null || token.isEmpty) {
      await _tokenStore.delete();
      return;
    }
    final uri = AppConfig.apiUri('api/admin/logout/', baseUrl: baseUrl);
    final headers = _headersWithToken(token);
    final request = client == null
        ? http.post(uri, headers: headers)
        : client!.post(uri, headers: headers);
    final response = await request.timeout(_requestTimeout);
    if (response.statusCode == 204 || response.statusCode == 401) {
      await _tokenStore.delete();
      return;
    }
    throw http.ClientException(
      'Unable to revoke the admin session (HTTP ${response.statusCode}).',
      uri,
    );
  }

  Future<void> expireSession() {
    if (_firebaseBackendEnabled) {
      return _firebaseGateway.signOut().then((_) => _tokenStore.delete());
    }
    return _tokenStore.delete();
  }

  Future<bool> resendEmailVerification() =>
      _firebaseGateway.resendEmailVerification();

  Future<bool> refreshEmailVerificationStatus() =>
      _firebaseGateway.refreshEmailVerificationStatus();

  Map<String, String> _headersWithToken(String token) => {
    'Accept': 'application/json',
    'Content-Type': 'application/json',
    if (token.isNotEmpty) 'Authorization': 'Token $token',
  };

  Map<String, dynamic> _decodeResponse(http.Response response) {
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is Map<String, dynamic>) return decoded;
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } on FormatException {
      if (response.statusCode >= 500) {
        throw AdminAuthException(
          'The server is temporarily unavailable (HTTP ${response.statusCode}).',
          response.statusCode,
        );
      }
    }
    throw AdminAuthException(
      'The server returned an invalid response (HTTP ${response.statusCode}).',
      response.statusCode,
    );
  }

  String _responseMessage() => 'Admin request failed.';
}
