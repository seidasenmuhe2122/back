import 'dart:convert';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

import '../config/app_config.dart';
import 'firestore_admin_access.dart';

/// Campaign metadata/history is stored in Firestore. Render is used only as
/// the trusted push-delivery gateway; it is not the durable data store.
class AdminNotificationService {
  AdminNotificationService({
    http.Client? client,
    this.baseUrl,
    this.idTokenProvider,
    FirebaseFirestore? firestore,
    FirebaseAuth? auth,
    FirestoreAdminAccess? access,
  }) : _client = client ?? http.Client(),
       _firestore = firestore, _auth = auth, _access = access;

  final http.Client _client;
  final String? baseUrl;
  final Future<String?> Function()? idTokenProvider;
  final FirebaseFirestore? _firestore;
  final FirebaseAuth? _auth;
  final FirestoreAdminAccess? _access;
  FirebaseFirestore get _db => _firestore ?? FirebaseFirestore.instance;
  FirebaseAuth get _firebaseAuth => _auth ?? FirebaseAuth.instance;
  FirestoreAdminAccess get _adminAccess => _access ?? FirestoreAdminAccess(auth: _auth, firestore: _firestore);

  Future<String> _token() async {
    final provider = idTokenProvider;
    final token = provider != null ? await provider() : await _firebaseAuth.currentUser?.getIdToken();
    if (token == null || token.trim().isEmpty) throw StateError('Your admin session has expired.');
    return token;
  }

  Future<List<Map<String, dynamic>>> history() async {
    await _adminAccess.requireAdmin();
    final snapshot = await _db.collection('adminNotifications')
        .orderBy('createdAt', descending: true).limit(200).get();
    return snapshot.docs.map((doc) => <String, dynamic>{...doc.data(), 'id': doc.id}).toList(growable: false);
  }

  Future<Map<String, dynamic>> send({required String title, required String body, String? idempotencyKey}) async {
    await _adminAccess.requireAdmin(superAdminOnly: true);
    final cleanTitle = title.trim();
    final cleanBody = body.trim();
    if (cleanTitle.isEmpty || cleanTitle.length > 120 || cleanBody.isEmpty || cleanBody.length > 2000) {
      throw ArgumentError('Notification title or message is invalid.');
    }
    final uri = AppConfig.apiUri('api/v1/admin/notifications/', baseUrl: baseUrl ?? AppConfig.adminApiBaseUrl);
    final response = await _client.post(uri, headers: {
      'Accept': 'application/json',
      'Content-Type': 'application/json',
      'Authorization': 'Bearer ${await _token()}',
    }, body: jsonEncode({
      'title': cleanTitle,
      'body': cleanBody,
      'target_type': 'all',
      // The gateway may use this key for safe retries; older gateways may ignore it.
      'idempotency_key': idempotencyKey ?? _newIdempotencyKey(),
    })).timeout(const Duration(seconds: 30));
    if (response.statusCode != 201 && response.statusCode != 200 && response.statusCode != 202) {
      throw StateError('Notification delivery failed (HTTP ${response.statusCode}).');
    }
    final decoded = jsonDecode(response.body);
    if (decoded is! Map) throw const FormatException('The notification service returned invalid data.');
    return Map<String, dynamic>.from(decoded);
  }

  String createIdempotencyKey() => _newIdempotencyKey();

  String _newIdempotencyKey() {
    final random = Random.secure();
    return List.generate(16, (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
  }
}
