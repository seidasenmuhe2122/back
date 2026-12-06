import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:royal_pro_flutter/services/admin_auth_service.dart';

class _FakeIdentity implements AdminFirebaseIdentity {
  _FakeIdentity({
    required this.uid,
    required this.email,
    required this.token,
    this.displayName,
    this.tokenError,
  });

  @override
  final String uid;

  @override
  final String? email;

  @override
  final String? displayName;

  AdminFirebaseToken token;
  final FirebaseAuthException? tokenError;
  bool? lastForceRefresh;
  int reloadCount = 0;
  int verificationEmailCount = 0;

  @override
  Future<void> reload() async {
    reloadCount++;
  }

  @override
  Future<void> sendEmailVerification() async {
    verificationEmailCount++;
  }

  @override
  Future<AdminFirebaseToken> getToken({required bool forceRefresh}) async {
    lastForceRefresh = forceRefresh;
    final error = tokenError;
    if (error != null) throw error;
    return token;
  }
}

class _FakeIdentityProvider implements AdminFirebaseIdentityProvider {
  _FakeIdentityProvider({this.identity, this.signInError});

  AdminFirebaseIdentity? identity;
  final FirebaseAuthException? signInError;
  int signOutCount = 0;
  String? signedInEmail;

  @override
  AdminFirebaseIdentity? get currentIdentity => identity;

  @override
  Future<AdminFirebaseIdentity> signIn({
    required String email,
    required String password,
  }) async {
    signedInEmail = email;
    final error = signInError;
    if (error != null) throw error;
    final signedInIdentity = identity;
    if (signedInIdentity == null) {
      throw StateError('Test identity was not configured.');
    }
    return signedInIdentity;
  }

  @override
  Future<void> signOut() async {
    signOutCount++;
    identity = null;
  }
}

class _FakeAdminRoleRepository implements AdminRoleRepository {
  _FakeAdminRoleRepository(this.role, {this.error});

  String? role;
  final Object? error;
  String? queriedUid;

  @override
  Future<String?> roleForUid(String uid) async {
    queriedUid = uid;
    final failure = error;
    if (failure != null) throw failure;
    return role;
  }
}

FirebaseAdminAuthGateway _gateway({
  required _FakeIdentityProvider identityProvider,
  required _FakeAdminRoleRepository roleRepository,
  bool emulatorMode = false,
}) => FirebaseAdminAuthGateway(
  identityProvider: identityProvider,
  roleRepository: roleRepository,
  initializeFirebase: () async {},
  emulatorMode: emulatorMode,
);

void main() {
  final expiresAt = DateTime.now().add(const Duration(hours: 1));

  test(
    'accepts a refreshed trusted admin claim matching the role record',
    () async {
      final identity = _FakeIdentity(
        uid: 'admin-1',
        email: 'admin@example.test',
        displayName: 'Test Admin',
        token: AdminFirebaseToken(
          claims: const {'role': 'editor', 'email_verified': true},
          expiresAt: expiresAt,
        ),
      );
      final provider = _FakeIdentityProvider(identity: identity);
      final gateway = _gateway(
        identityProvider: provider,
        roleRepository: _FakeAdminRoleRepository('editor'),
      );

      final session = await gateway.signIn(
        email: ' admin@example.test ',
        password: '',
      );

      expect(session.username, 'Test Admin');
      expect(session.role, 'editor');
      expect(session.expiresAt, expiresAt);
      expect(identity.lastForceRefresh, isTrue);
      expect(identity.reloadCount, 1);
      expect(provider.signedInEmail, 'admin@example.test');
      expect(provider.signOutCount, 0);
    },
  );

  test(
    'recognizes the configured Firebase account by its server role',
    () async {
      const uid = 'aZTay7p9bsWfroiJZ8c1QZLN3mt2';
      const email = 'seidasenmuhe2122@gmail.com';
      final provider = _FakeIdentityProvider(
        identity: _FakeIdentity(
          uid: uid,
          email: email,
          token: AdminFirebaseToken(
            claims: const {'role': 'superadmin', 'email_verified': true},
            expiresAt: expiresAt,
          ),
        ),
      );
      final roles = _FakeAdminRoleRepository('superadmin');
      final gateway = _gateway(
        identityProvider: provider,
        roleRepository: roles,
      );

      final session = await gateway.signIn(email: email, password: '');

      expect(session.role, 'superadmin');
      expect(roles.queriedUid, uid);
      expect(provider.signedInEmail, email);
    },
  );

  test(
    'rejects a signed-in identity that differs from the entered email',
    () async {
      final provider = _FakeIdentityProvider(
        identity: _FakeIdentity(
          uid: 'different-account',
          email: 'other@example.test',
          token: AdminFirebaseToken(
            claims: const {'role': 'superadmin', 'email_verified': true},
            expiresAt: expiresAt,
          ),
        ),
      );
      final roles = _FakeAdminRoleRepository('superadmin');
      final gateway = _gateway(
        identityProvider: provider,
        roleRepository: roles,
      );

      await expectLater(
        gateway.signIn(email: 'admin@example.test', password: ''),
        throwsA(
          isA<AdminAuthException>()
              .having((error) => error.statusCode, 'statusCode', 403)
              .having(
                (error) => error.message,
                'message',
                contains('does not match'),
              ),
        ),
      );

      expect(provider.signOutCount, 1);
      expect(roles.queriedUid, isNull);
    },
  );

  test('requires verified email before checking privileged roles', () async {
    final provider = _FakeIdentityProvider(
      identity: _FakeIdentity(
        uid: 'reader-1',
        email: 'reader@example.test',
        token: AdminFirebaseToken(
          claims: const {'role': 'superadmin', 'email_verified': false},
          expiresAt: expiresAt,
        ),
      ),
    );
    final roles = _FakeAdminRoleRepository('superadmin');
    final gateway = _gateway(identityProvider: provider, roleRepository: roles);

    await expectLater(
      gateway.signIn(email: 'reader@example.test', password: ''),
      throwsA(
        isA<AdminAuthException>()
            .having(
              (error) => error.requiresEmailVerification,
              'requiresEmailVerification',
              isTrue,
            )
            .having((error) => error.statusCode, 'statusCode', 403),
      ),
    );

    expect(roles.queriedUid, isNull);
    expect(provider.signOutCount, 0);
  });

  test('treats a missing email verification claim as unverified', () async {
    final provider = _FakeIdentityProvider(
      identity: _FakeIdentity(
        uid: 'admin-1',
        email: 'admin@example.test',
        token: AdminFirebaseToken(
          claims: const {'role': 'superadmin'},
          expiresAt: expiresAt,
        ),
      ),
    );
    final gateway = _gateway(
      identityProvider: provider,
      roleRepository: _FakeAdminRoleRepository('superadmin'),
    );

    await expectLater(
      gateway.currentSession(),
      throwsA(
        isA<AdminAuthException>().having(
          (error) => error.requiresEmailVerification,
          'requiresEmailVerification',
          isTrue,
        ),
      ),
    );
  });

  test(
    'resends verification and refreshes the claim after returning',
    () async {
      final identity = _FakeIdentity(
        uid: 'reader-1',
        email: 'reader@example.test',
        token: AdminFirebaseToken(
          claims: const {'email_verified': false},
          expiresAt: expiresAt,
        ),
      );
      final provider = _FakeIdentityProvider(identity: identity);
      final gateway = _gateway(
        identityProvider: provider,
        roleRepository: _FakeAdminRoleRepository(null),
      );

      expect(await gateway.resendEmailVerification(), isTrue);
      expect(identity.verificationEmailCount, 1);
      expect(identity.lastForceRefresh, isTrue);

      identity.token = AdminFirebaseToken(
        claims: const {'email_verified': true},
        expiresAt: expiresAt,
      );
      expect(await gateway.refreshEmailVerificationStatus(), isTrue);
      expect(identity.reloadCount, 2);
      expect(identity.lastForceRefresh, isTrue);
    },
  );

  test('does not resend verification after the email is verified', () async {
    final identity = _FakeIdentity(
      uid: 'reader-1',
      email: 'reader@example.test',
      token: AdminFirebaseToken(
        claims: const {'email_verified': true},
        expiresAt: expiresAt,
      ),
    );
    final gateway = _gateway(
      identityProvider: _FakeIdentityProvider(identity: identity),
      roleRepository: _FakeAdminRoleRepository(null),
    );

    expect(await gateway.resendEmailVerification(), isFalse);
    expect(identity.verificationEmailCount, 0);
  });

  test('maps invalid Firebase credentials to a safe 401 message', () async {
    final provider = _FakeIdentityProvider(
      signInError: FirebaseAuthException(code: 'invalid-credential'),
    );
    final gateway = _gateway(
      identityProvider: provider,
      roleRepository: _FakeAdminRoleRepository(null),
    );

    await expectLater(
      gateway.signIn(email: 'user@example.test', password: ''),
      throwsA(
        isA<AdminAuthException>()
            .having((error) => error.statusCode, 'statusCode', 401)
            .having(
              (error) => error.message,
              'message',
              'Invalid email or password.',
            ),
      ),
    );
  });

  test('maps disabled Firebase accounts to a safe 403 message', () async {
    final gateway = _gateway(
      identityProvider: _FakeIdentityProvider(
        signInError: FirebaseAuthException(code: 'user-disabled'),
      ),
      roleRepository: _FakeAdminRoleRepository(null),
    );

    await expectLater(
      gateway.signIn(email: 'user@example.test', password: ''),
      throwsA(
        isA<AdminAuthException>()
            .having((error) => error.statusCode, 'statusCode', 403)
            .having(
              (error) => error.message,
              'message',
              'This account is disabled. Contact support.',
            ),
      ),
    );
  });

  test('rejects a non-admin account and signs it out', () async {
    final provider = _FakeIdentityProvider(
      identity: _FakeIdentity(
        uid: 'reader-1',
        email: 'reader@example.test',
        token: AdminFirebaseToken(
          claims: const {'role': 'subscriber', 'email_verified': true},
          expiresAt: expiresAt,
        ),
      ),
    );
    final gateway = _gateway(
      identityProvider: provider,
      roleRepository: _FakeAdminRoleRepository('subscriber'),
    );

    await expectLater(
      gateway.signIn(email: 'reader@example.test', password: ''),
      throwsA(
        isA<AdminAuthException>().having(
          (error) => error.statusCode,
          'statusCode',
          403,
        ),
      ),
    );
    expect(provider.signOutCount, 1);
    expect(provider.identity, isNull);
  });

  test(
    'rejects a forged or stale role record that disagrees with the claim',
    () async {
      final provider = _FakeIdentityProvider(
        identity: _FakeIdentity(
          uid: 'reader-1',
          email: 'reader@example.test',
          token: AdminFirebaseToken(
            claims: const {'role': 'editor', 'email_verified': true},
            expiresAt: expiresAt,
          ),
        ),
      );
      final gateway = _gateway(
        identityProvider: provider,
        roleRepository: _FakeAdminRoleRepository('subscriber'),
      );

      await expectLater(
        gateway.signIn(email: 'reader@example.test', password: ''),
        throwsA(
          isA<AdminAuthException>().having(
            (error) => error.statusCode,
            'statusCode',
            403,
          ),
        ),
      );
      expect(provider.signOutCount, 1);
    },
  );

  test(
    'rejects a role claim when its Firestore role document is missing',
    () async {
      final provider = _FakeIdentityProvider(
        identity: _FakeIdentity(
          uid: 'admin-1',
          email: 'admin@example.test',
          token: AdminFirebaseToken(
            claims: const {'role': 'superadmin', 'email_verified': true},
            expiresAt: expiresAt,
          ),
        ),
      );
      final gateway = _gateway(
        identityProvider: provider,
        roleRepository: _FakeAdminRoleRepository(null),
      );

      await expectLater(
        gateway.signIn(email: 'admin@example.test', password: ''),
        throwsA(
          isA<AdminAuthException>().having(
            (error) => error.statusCode,
            'statusCode',
            403,
          ),
        ),
      );
      expect(provider.signOutCount, 1);
    },
  );

  test('rejects a role document when its custom claim is missing', () async {
    final provider = _FakeIdentityProvider(
      identity: _FakeIdentity(
        uid: 'admin-1',
        email: 'admin@example.test',
        token: AdminFirebaseToken(
          claims: const {'email_verified': true},
          expiresAt: expiresAt,
        ),
      ),
    );
    final gateway = _gateway(
      identityProvider: provider,
      roleRepository: _FakeAdminRoleRepository('superadmin'),
    );

    await expectLater(
      gateway.signIn(email: 'admin@example.test', password: ''),
      throwsA(
        isA<AdminAuthException>().having(
          (error) => error.statusCode,
          'statusCode',
          403,
        ),
      ),
    );
    expect(provider.signOutCount, 1);
  });

  test(
    'reports an unavailable Auth Emulator without exposing details',
    () async {
      final provider = _FakeIdentityProvider(
        signInError: FirebaseAuthException(
          code: 'network-request-failed',
          message: 'private emulator diagnostic',
        ),
      );
      final gateway = _gateway(
        identityProvider: provider,
        roleRepository: _FakeAdminRoleRepository(null),
        emulatorMode: true,
      );

      await expectLater(
        gateway.signIn(email: 'user@example.test', password: ''),
        throwsA(
          isA<AdminAuthException>()
              .having((error) => error.statusCode, 'statusCode', 503)
              .having(
                (error) => error.message,
                'message',
                contains('Firebase Auth Emulator is unavailable'),
              )
              .having(
                (error) => error.message,
                'message',
                isNot(contains('private emulator diagnostic')),
              ),
        ),
      );
    },
  );

  test(
    'reports role-record network failures without exposing server details',
    () async {
      final provider = _FakeIdentityProvider(
        identity: _FakeIdentity(
          uid: 'admin-1',
          email: 'admin@example.test',
          token: AdminFirebaseToken(
            claims: const {'role': 'editor', 'email_verified': true},
            expiresAt: expiresAt,
          ),
        ),
      );
      final gateway = _gateway(
        identityProvider: provider,
        roleRepository: _FakeAdminRoleRepository(
          null,
          error: FirebaseAuthException(
            code: 'network-request-failed',
            message: 'private firestore diagnostic',
          ),
        ),
      );

      await expectLater(
        gateway.signIn(email: 'admin@example.test', password: ''),
        throwsA(
          isA<AdminAuthException>()
              .having((error) => error.statusCode, 'statusCode', 503)
              .having(
                (error) => error.message,
                'message',
                contains('Unable to verify administrator access'),
              )
              .having(
                (error) => error.message,
                'message',
                isNot(contains('private firestore diagnostic')),
              ),
        ),
      );
    },
  );

  test('rejects an expired admin session', () async {
    final provider = _FakeIdentityProvider(
      identity: _FakeIdentity(
        uid: 'admin-1',
        email: 'admin@example.test',
        token: AdminFirebaseToken(
          claims: const {'role': 'superadmin', 'email_verified': true},
          expiresAt: DateTime.now().subtract(const Duration(minutes: 1)),
        ),
      ),
    );
    final gateway = _gateway(
      identityProvider: provider,
      roleRepository: _FakeAdminRoleRepository('superadmin'),
    );

    await expectLater(
      gateway.currentSession(),
      throwsA(
        isA<AdminAuthException>().having(
          (error) => error.statusCode,
          'statusCode',
          401,
        ),
      ),
    );
  });

  test('reports ID token refresh failure before querying Firestore', () async {
    final identity = _FakeIdentity(
      uid: 'admin-1',
      email: 'admin@example.test',
      token: AdminFirebaseToken(
        claims: const {'role': 'superadmin', 'email_verified': true},
        expiresAt: expiresAt,
      ),
      tokenError: FirebaseAuthException(
        code: 'user-token-expired',
        message: 'token refresh failed',
      ),
    );
    final provider = _FakeIdentityProvider(identity: identity);
    final roles = _FakeAdminRoleRepository('superadmin');
    final gateway = _gateway(identityProvider: provider, roleRepository: roles);

    await expectLater(
      gateway.signIn(email: 'admin@example.test', password: ''),
      throwsA(
        isA<AdminAuthException>()
            .having((error) => error.statusCode, 'statusCode', 401)
            .having(
              (error) => error.message,
              'message',
              contains('session has expired'),
            ),
      ),
    );

    expect(identity.lastForceRefresh, isTrue);
    expect(roles.queriedUid, isNull);
  });

  test(
    'explains when Firebase Email/Password sign-in is not enabled',
    () async {
      final provider = _FakeIdentityProvider(
        signInError: FirebaseAuthException(code: 'operation-not-allowed'),
      );
      final gateway = _gateway(
        identityProvider: provider,
        roleRepository: _FakeAdminRoleRepository(null),
      );

      await expectLater(
        gateway.signIn(email: 'user@example.test', password: ''),
        throwsA(
          isA<AdminAuthException>()
              .having((error) => error.statusCode, 'statusCode', 503)
              .having(
                (error) => error.message,
                'message',
                contains('not enabled'),
              ),
        ),
      );
    },
  );

  test('rejects missing current Firebase identity', () async {
    final gateway = _gateway(
      identityProvider: _FakeIdentityProvider(),
      roleRepository: _FakeAdminRoleRepository(null),
    );

    await expectLater(
      gateway.currentSession(),
      throwsA(
        isA<AdminAuthException>().having(
          (error) => error.statusCode,
          'statusCode',
          401,
        ),
      ),
    );
  });
}
