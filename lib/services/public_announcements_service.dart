import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'firestore_admin_access.dart';

class PublicAnnouncement {
  const PublicAnnouncement({
    required this.id,
    required this.title,
    required this.body,
    required this.publishedAt,
    this.articleId,
    this.imageUrl,
  });

  final String id;
  final String title;
  final String body;
  final DateTime publishedAt;
  final int? articleId;
  final String? imageUrl;

  factory PublicAnnouncement.fromMap(String id, Map<String, dynamic> data) {
    final title = data['title'];
    final body = data['body'];
    final rawArticleId = data['articleId'];
    final rawPublishedAt = data['publishedAt'];
    final rawImageUrl = data['imageUrl'];
    final publishedAt = switch (rawPublishedAt) {
      Timestamp value => value.toDate(),
      String value => DateTime.tryParse(value),
      _ => null,
    };
    if (id.isEmpty ||
        title is! String ||
        title.trim().isEmpty ||
        body is! String ||
        rawArticleId != null &&
            (int.tryParse(rawArticleId.toString()) ?? 0) <= 0 ||
        rawImageUrl != null &&
            (rawImageUrl is! String || !_isValidImageUrl(rawImageUrl)) ||
        publishedAt == null) {
      throw const FormatException('Invalid Firebase announcement data.');
    }

    return PublicAnnouncement(
      id: id,
      title: title,
      body: body,
      publishedAt: publishedAt,
      articleId: rawArticleId == null
          ? null
          : int.parse(rawArticleId.toString()),
      imageUrl: rawImageUrl == null ? null : rawImageUrl as String,
    );
  }

  static bool _isValidImageUrl(String value) {
    final uri = Uri.tryParse(value);
    return uri != null &&
        uri.scheme == 'https' &&
        uri.host.isNotEmpty &&
        uri.userInfo.isEmpty;
  }
}

class AnnouncementApiException implements Exception {
  const AnnouncementApiException(this.statusCode, this.message);

  final int statusCode;
  final String message;

  @override
  String toString() => message;
}

class AdminAnnouncement {
  const AdminAnnouncement({
    required this.id,
    required this.title,
    required this.body,
    required this.status,
    this.publishedAt,
    this.articleId,
    this.imageUrl,
    this.publishedBy,
  });

  final String id;
  final String title;
  final String body;
  final String status;
  final DateTime? publishedAt;
  final int? articleId;
  final String? imageUrl;
  final String? publishedBy;

  factory AdminAnnouncement.fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    final title = json['title'];
    final body = json['body'];
    final status = json['status'];
    final rawArticleId = json['articleId'];
    final rawImageUrl = json['imageUrl'];
    final rawPublishedAt = json['publishedAt'];
    final rawPublishedBy = json['publishedBy'];
    final publishedAt = switch (rawPublishedAt) {
      null => null,
      String value => DateTime.tryParse(value),
      Timestamp value => value.toDate(),
      _ => null,
    };
    final articleId = switch (rawArticleId) {
      null => null,
      int value when value > 0 => value,
      String value => int.tryParse(value),
      _ => null,
    };
    if (id is! String ||
        id.isEmpty ||
        title is! String ||
        title.trim().isEmpty ||
        body is! String ||
        body.trim().isEmpty ||
        status is! String ||
        !{'published', 'unpublished'}.contains(status) ||
        rawArticleId != null && (articleId == null || articleId <= 0) ||
        rawImageUrl != null &&
            (rawImageUrl is! String ||
                rawImageUrl.isNotEmpty &&
                    !PublicAnnouncementsService._isValidImageUrl(
                      rawImageUrl,
                    )) ||
        rawPublishedAt != null && publishedAt == null ||
        rawPublishedBy != null && rawPublishedBy is! String) {
      throw const FormatException('Invalid admin announcement data.');
    }

    return AdminAnnouncement(
      id: id,
      title: title,
      body: body,
      status: status,
      publishedAt: publishedAt,
      articleId: articleId,
      imageUrl:
          rawImageUrl == null || (rawImageUrl is String && rawImageUrl.isEmpty)
          ? null
          : rawImageUrl as String?,
      publishedBy: rawPublishedBy as String?,
    );
  }
}

class AdminAnnouncementsApi {
  AdminAnnouncementsApi({
    this.baseUrl,
    this.client,
    this.idTokenProvider,
    FirebaseFirestore? firestore,
    FirebaseAuth? auth,
    FirestoreAdminAccess? access,
  }) : _firestore = firestore,
       _auth = auth,
       _access = access;

  final String? baseUrl;
  final http.Client? client;
  final Future<String?> Function()? idTokenProvider;
  final FirebaseFirestore? _firestore;
  final FirebaseAuth? _auth;
  final FirestoreAdminAccess? _access;
  FirebaseFirestore get _db => _firestore ?? FirebaseFirestore.instance;
  FirebaseAuth get _firebaseAuth => _auth ?? FirebaseAuth.instance;
  FirestoreAdminAccess get _adminAccess =>
      _access ?? FirestoreAdminAccess(auth: _auth, firestore: _firestore);

  Future<void> _audit(String action, String id) async {
    try {
      final role = await _adminAccess.requireAdmin();
      await _db.collection('auditLogs').add({
        'actorUid': _firebaseAuth.currentUser!.uid,
        'actorRole': role,
        'action': action,
        'entityType': 'publicAnnouncements',
        'entityId': id,
        'details': const <String, dynamic>{},
        'createdAt': FieldValue.serverTimestamp(),
      });
    } catch (_) {}
  }

  Future<List<AdminAnnouncement>> fetchAnnouncements() async {
    await _adminAccess.requireAdmin();
    final snapshot = await _db
        .collection('publicAnnouncements')
        .orderBy('createdAt', descending: true)
        .limit(200)
        .get();
    return snapshot.docs
        .map((doc) => AdminAnnouncement.fromJson({...doc.data(), 'id': doc.id}))
        .toList(growable: false);
  }

  Future<AdminAnnouncement> fetchAnnouncement(String id) async {
    _validateId(id);
    await _adminAccess.requireAdmin();
    final doc = await _db.collection('publicAnnouncements').doc(id).get();
    if (!doc.exists || doc.data() == null)
      throw StateError('Announcement not found.');
    return AdminAnnouncement.fromJson({...doc.data()!, 'id': doc.id});
  }

  Future<void> createAnnouncement({
    required String title,
    required String body,
    int? articleId,
    String? imageUrl,
    String? status,
    String? idempotencyKey,
  }) async {
    await _adminAccess.requireAdmin();
    final cleanTitle = title.trim();
    final cleanBody = body.trim();
    final cleanStatus = status ?? 'published';
    final cleanImage = imageUrl?.trim();
    if (cleanTitle.isEmpty ||
        cleanTitle.length > 120 ||
        cleanBody.isEmpty ||
        cleanBody.length > 1000 ||
        !{'published', 'unpublished'}.contains(cleanStatus) ||
        articleId != null && articleId <= 0 ||
        cleanImage != null &&
            cleanImage.isNotEmpty &&
            !PublicAnnouncementsService._isValidImageUrl(cleanImage)) {
      throw ArgumentError('Announcement fields are invalid.');
    }
    final ref = _db.collection('publicAnnouncements').doc();
    await ref.set({
      'title': cleanTitle,
      'body': cleanBody,
      'articleId': articleId,
      'imageUrl': cleanImage == null || cleanImage.isEmpty ? null : cleanImage,
      'status': cleanStatus,
      'audience': 'all',
      'publishedAt': cleanStatus == 'published'
          ? FieldValue.serverTimestamp()
          : null,
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
      'publishedBy': _firebaseAuth.currentUser!.uid,
    });
    await _audit('announcement_create', ref.id);
  }

  Future<void> updateAnnouncement({
    required String id,
    required String title,
    required String body,
    required int? articleId,
    required String imageUrl,
    required String status,
  }) async {
    _validateId(id);
    await _adminAccess.requireAdmin();
    final cleanTitle = title.trim(),
        cleanBody = body.trim(),
        cleanImage = imageUrl.trim();
    if (cleanTitle.isEmpty ||
        cleanTitle.length > 120 ||
        cleanBody.isEmpty ||
        cleanBody.length > 1000 ||
        !{'published', 'unpublished'}.contains(status) ||
        articleId != null && articleId <= 0 ||
        cleanImage.isNotEmpty &&
            !PublicAnnouncementsService._isValidImageUrl(cleanImage)) {
      throw ArgumentError('Announcement fields are invalid.');
    }
    await _db.collection('publicAnnouncements').doc(id).update({
      'title': cleanTitle,
      'body': cleanBody,
      'articleId': articleId,
      'imageUrl': cleanImage.isEmpty ? null : cleanImage,
      'status': status,
      'audience': 'all',
      'publishedAt': status == 'published'
          ? FieldValue.serverTimestamp()
          : null,
      'updatedAt': FieldValue.serverTimestamp(),
      'publishedBy': _firebaseAuth.currentUser!.uid,
    });
    await _audit('announcement_update', id);
  }

  Future<void> deleteAnnouncement(String id) async {
    _validateId(id);
    await _adminAccess.requireAdmin(superAdminOnly: true);
    await _db.collection('publicAnnouncements').doc(id).delete();
    await _audit('announcement_delete', id);
  }

  void _validateId(String id) {
    if (id.trim().isEmpty || id.contains('/'))
      throw ArgumentError.value(id, 'id');
  }
}

class PublicAnnouncementsService {
  PublicAnnouncementsService._();

  static Query<Map<String, dynamic>> _announcementsQuery(
    FirebaseFirestore firestore,
  ) {
    return firestore
        .collection('publicAnnouncements')
        .where('status', isEqualTo: 'published')
        .where('audience', isEqualTo: 'all')
        .orderBy('publishedAt', descending: true)
        .limit(100);
  }

  static Future<List<PublicAnnouncement>> fetchAnnouncements({
    FirebaseFirestore? firestore,
  }) async {
    final snapshot = await _announcementsQuery(
      firestore ?? FirebaseFirestore.instance,
    ).get().timeout(const Duration(seconds: 12));
    return parseAnnouncements([
      for (final document in snapshot.docs)
        (id: document.id, data: document.data()),
    ]);
  }

  static Stream<List<PublicAnnouncement>> watchAnnouncements({
    FirebaseFirestore? firestore,
  }) {
    return _announcementsQuery(firestore ?? FirebaseFirestore.instance)
        .snapshots()
        .map(
          (snapshot) => parseAnnouncements([
            for (final document in snapshot.docs)
              (id: document.id, data: document.data()),
          ]),
        );
  }

  static List<PublicAnnouncement> parseAnnouncements(
    Iterable<({String id, Map<String, dynamic> data})> documents,
  ) {
    final announcements = <PublicAnnouncement>[];
    for (final document in documents) {
      try {
        announcements.add(
          PublicAnnouncement.fromMap(document.id, document.data),
        );
      } on FormatException catch (error, stackTrace) {
        FlutterError.reportError(
          FlutterErrorDetails(
            exception: error,
            stack: stackTrace,
            library: 'public announcements',
            context: ErrorDescription(
              'while parsing a Firestore announcement document',
            ),
          ),
        );
      }
    }
    return announcements.toList(growable: false);
  }

  static Future<void> publishAnnouncement({
    required String title,
    required String body,
    int? articleId,
    String? imageUrl,
    String? status,
    String? idempotencyKey,
    String? baseUrl,
    http.Client? client,
    Future<String?> Function()? idTokenProvider,
  }) async {
    final api = AdminAnnouncementsApi(
      baseUrl: baseUrl,
      client: client,
      idTokenProvider: idTokenProvider,
    );
    await api.createAnnouncement(
      title: title,
      body: body,
      articleId: articleId,
      imageUrl: imageUrl,
      status: status,
      idempotencyKey: idempotencyKey,
    );
  }

  static bool _isValidImageUrl(String value) {
    final uri = Uri.tryParse(value);
    return uri != null &&
        uri.scheme == 'https' &&
        uri.host.isNotEmpty &&
        uri.userInfo.isEmpty;
  }
}
