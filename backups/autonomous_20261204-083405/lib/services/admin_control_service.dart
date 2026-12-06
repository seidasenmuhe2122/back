import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'firestore_admin_access.dart';

class AdminControlService {
  AdminControlService({
    FirebaseFirestore? firestore,
    FirebaseAuth? auth,
    FirestoreAdminAccess? access,
    Object? client,
    String? _baseUrl,
  }) : _firestore = firestore, _auth = auth, _access = access;

  final FirebaseFirestore? _firestore;
  final FirebaseAuth? _auth;
  final FirestoreAdminAccess? _access;
  FirebaseFirestore get _db => _firestore ?? FirebaseFirestore.instance;
  FirebaseAuth get _firebaseAuth => _auth ?? FirebaseAuth.instance;
  FirestoreAdminAccess get _adminAccess => _access ?? FirestoreAdminAccess(auth: _auth, firestore: _firestore);

  Future<void> _audit(String action, String entityType, String entityId, Map<String, dynamic> details) async {
    try {
      final role = await _adminAccess.requireAdmin();
      await _db.collection('auditLogs').add({
        'actorUid': _firebaseAuth.currentUser!.uid, 'actorRole': role,
        'action': action, 'entityType': entityType, 'entityId': entityId,
        'details': details, 'createdAt': FieldValue.serverTimestamp(),
      });
    } catch (_) {}
  }

  Future<List<Map<String, dynamic>>> users({String? search}) async {
    final currentRole = await _adminAccess.requireAdmin();
    final snapshot = await _db.collection('users').orderBy('createdAt', descending: true).limit(300).get();
    final term = search?.trim().toLowerCase() ?? '';
    return snapshot.docs.map((doc) => <String, dynamic>{
      ...doc.data(),
      'id': doc.id,
      'uid': doc.id,
      'is_active': doc.data()['isActive'] != false,
      'username': doc.data()['username'] ?? doc.data()['displayName'] ?? doc.id,
      'role': doc.data()['role'] ?? doc.data()['legacyRole'] ?? 'subscriber',
      'email': doc.data()['email'] ?? '',
      'canManage': currentRole == 'superadmin',
    }).where((user) => term.isEmpty || '${user['username']} ${user['email']} ${user['displayName']}'.toLowerCase().contains(term)).toList(growable: false);
  }

  /// Only profile-level suspension is supported from the app. Firebase Auth
  /// account disable/delete and role provisioning remain owner-console tasks.
  Future<Map<String, dynamic>> updateUser(
    Object id, {bool? isActive, String? role}
  ) async {
    await _adminAccess.requireAdmin(superAdminOnly: true);
    if (role != null) {
      throw StateError('Admin roles must be provisioned by the owner in Firebase Console.');
    }
    final uid = id.toString();
    if (uid.isEmpty || uid.contains('/')) throw ArgumentError.value(id, 'id');
    if (isActive == null) throw ArgumentError('No supported user change supplied.');
    await _db.collection('users').doc(uid).update({
      'isActive': isActive,
      'moderatedAt': FieldValue.serverTimestamp(),
      'moderatedBy': _firebaseAuth.currentUser!.uid,
    });
    await _audit('user_app_access_change', 'users', uid, {'isActive': isActive});
    return (await _db.collection('users').doc(uid).get()).data() ?? <String, dynamic>{};
  }

  Future<Map<String, dynamic>> settings() async {
    final currentRole = await _adminAccess.requireAdmin();
    final publicDoc = await _db.collection('appSettings').doc('public').get();
    final adminDoc = await _db.collection('adminSettings').doc('app').get();
    final merged = <String, dynamic>{...?publicDoc.data(), ...?adminDoc.data(), 'canManageSettings': currentRole == 'superadmin'};
    const aliases = <String, String>{
      'adsEnabled': 'ads_enabled',
      'bannerAdUnitId': 'banner_ad_unit_id',
      'nativeAdUnitId': 'native_ad_unit_id',
      'interstitialAdUnitId': 'interstitial_ad_unit_id',
      'rewardedAdUnitId': 'rewarded_ad_unit_id',
      'maintenanceMode': 'maintenance_mode',
      'maintenanceMessage': 'maintenance_message',
      'minimumAppVersion': 'minimum_app_version',
      'latestAppVersion': 'latest_app_version',
      'supportEmail': 'support_email',
      'privacyPolicyUrl': 'privacy_policy_url',
      'termsUrl': 'terms_url',
      'appName': 'app_name',
    };
    for (final entry in aliases.entries) {
      if (merged.containsKey(entry.key)) merged[entry.value] = merged[entry.key];
    }
    return merged;
  }

  Future<Map<String, dynamic>> updateSettings(Map<String, dynamic> changes) async {
    await _adminAccess.requireAdmin(superAdminOnly: true);
    const aliases = <String, String>{
      'ads_enabled': 'adsEnabled',
      'banner_ad_unit_id': 'bannerAdUnitId',
      'native_ad_unit_id': 'nativeAdUnitId',
      'interstitial_ad_unit_id': 'interstitialAdUnitId',
      'rewarded_ad_unit_id': 'rewardedAdUnitId',
      'maintenance_mode': 'maintenanceMode',
      'maintenance_message': 'maintenanceMessage',
      'minimum_app_version': 'minimumAppVersion',
      'latest_app_version': 'latestAppVersion',
      'support_email': 'supportEmail',
      'privacy_policy_url': 'privacyPolicyUrl',
      'terms_url': 'termsUrl',
    };
    const allowed = {
      'adsEnabled', 'bannerAdUnitId', 'nativeAdUnitId', 'interstitialAdUnitId',
      'rewardedAdUnitId', 'maintenanceMode', 'maintenanceMessage', 'minimumAppVersion', 'latestAppVersion',
      'supportEmail', 'privacyPolicyUrl', 'termsUrl',
    };
    final normalized = <String, dynamic>{};
    for (final entry in changes.entries) {
      final key = aliases[entry.key] ?? entry.key;
      final value = entry.value;
      if (!allowed.contains(key)) throw ArgumentError('Unsupported or sensitive setting supplied.');
      if ((key == 'adsEnabled' || key == 'maintenanceMode') && value is! bool) {
        throw ArgumentError('$key must be a boolean.');
      }
      if (key == 'maintenanceMessage' && (value is! String || value.length > 500)) {
        throw ArgumentError('Maintenance message must be 500 characters or fewer.');
      }
      if ({'bannerAdUnitId', 'nativeAdUnitId', 'interstitialAdUnitId', 'rewardedAdUnitId'}.contains(key)) {
        if (value is! String || value.isNotEmpty && !RegExp(r'^ca-app-pub-\d{16}/\d{10}$').hasMatch(value)) {
          throw ArgumentError('$key is not a valid AdMob Ad Unit ID.');
        }
      }
      if ({'minimumAppVersion', 'latestAppVersion'}.contains(key) &&
          (value is! String || !RegExp(r'^\d+(?:\.\d+){0,2}$').hasMatch(value))) {
        throw ArgumentError('$key is not a valid version.');
      }
      normalized[key] = value;
    }
    final payload = <String, dynamic>{
      ...normalized,
      'updatedAt': FieldValue.serverTimestamp(),
      'updatedBy': _firebaseAuth.currentUser!.uid,
    };
    final publicChanges = <String, dynamic>{
      ...normalized,
      'updatedAt': FieldValue.serverTimestamp(),
    };
    final batch = _db.batch();
    batch.set(_db.collection('adminSettings').doc('app'), payload, SetOptions(merge: true));
    batch.set(_db.collection('appSettings').doc('public'), publicChanges, SetOptions(merge: true));
    await batch.commit();
    await _audit('app_settings_update', 'adminSettings', 'app', {'keys': normalized.keys.toList()});
    return settings();
  }

  Future<Map<String, dynamic>> analytics({String timeframe = 'daily'}) async {
    await _adminAccess.requireAdmin();
    final now = DateTime.now();
    final startAt = switch (timeframe) {
      'hourly' => now.subtract(const Duration(hours: 1)),
      'weekly' => now.subtract(const Duration(days: 7)),
      'monthly' => now.subtract(const Duration(days: 30)),
      'all' => now.subtract(const Duration(days: 3650)),
      _ => now.subtract(const Duration(days: 1)),
    };
    final start = Timestamp.fromDate(startAt);
    final users = _db.collection('users');
    final articles = _db.collection('news');
    final feedback = _db.collection('feedback');
    final events = _db.collection('analyticsEvents').where('createdAt', isGreaterThanOrEqualTo: start);
    final counts = await Future.wait([
      articles.count().get(),
      articles.where('status', isEqualTo: 'published').count().get(),
      articles.where('status', isEqualTo: 'draft').count().get(),
      users.count().get(),
      users.where('isActive', isEqualTo: false).count().get(),
      feedback.count().get(),
      feedback.where('status', isEqualTo: 'open').count().get(),
      events.count().get(),
    ]);
    return {
      'timeframe': timeframe,
      'total_articles': counts[0].count ?? 0,
      'published_articles': counts[1].count ?? 0,
      'draft_articles': counts[2].count ?? 0,
      'total_users': counts[3].count ?? 0,
      'active_users': (counts[3].count ?? 0) - (counts[4].count ?? 0),
      'total_feedback': counts[5].count ?? 0,
      'open_feedback': counts[6].count ?? 0,
      'total_events': counts[7].count ?? 0,
    };
  }

  Future<List<Map<String, dynamic>>> auditLogs({String? search}) async {
    await _adminAccess.requireAdmin();
    final snapshot = await _db.collection('auditLogs').orderBy('createdAt', descending: true).limit(300).get();
    final term = search?.trim().toLowerCase() ?? '';
    return snapshot.docs.map((doc) => <String, dynamic>{...doc.data(), 'id': doc.id}).where((item) => term.isEmpty || item.values.join(' ').toLowerCase().contains(term)).toList(growable: false);
  }
}
