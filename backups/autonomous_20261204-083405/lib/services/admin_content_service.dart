import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as image;

import 'firebase_content_repository.dart';
import 'firestore_admin_access.dart';

class AdminContentOperationUnavailable implements Exception {
  const AdminContentOperationUnavailable(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Direct Firestore content administration. Render is deliberately not used
/// for articles, categories, tags or image bytes.
class AdminContentService {
  AdminContentService({
    this.baseUrl,
    Object? client,
    this.idTokenProvider,
    FirebaseFirestore? firestore,
    FirebaseAuth? auth,
    FirestoreAdminAccess? access,
  }) : _firestore = firestore, _auth = auth, _access = access;

  final String? baseUrl;
  final Future<String?> Function()? idTokenProvider;
  final FirebaseFirestore? _firestore;
  final FirebaseAuth? _auth;
  final FirestoreAdminAccess? _access;
  FirebaseFirestore get _db => _firestore ?? FirebaseFirestore.instance;
  FirebaseAuth get _firebaseAuth => _auth ?? FirebaseAuth.instance;
  FirestoreAdminAccess get _adminAccess => _access ?? FirestoreAdminAccess(auth: _auth, firestore: _firestore);

  static const int maxFirestoreImageBytes = 900 * 1024;

  Future<void> _audit(String action, String entityType, String entityId, Map<String, dynamic> details) async {
    try {
      final role = await _adminAccess.requireAdmin();
      await _db.collection('auditLogs').add({
        'actorUid': _firebaseAuth.currentUser!.uid,
        'actorRole': role,
        'action': action,
        'entityType': entityType,
        'entityId': entityId,
        'details': details,
        'createdAt': FieldValue.serverTimestamp(),
      });
    } catch (error) {
      debugPrint('VEN APP audit write unavailable (${error.runtimeType}).');
    }
  }

  Future<List<Map<String, dynamic>>> loadNews() async {
    await _adminAccess.requireAdmin();
    final snapshot = await _db.collection('news').orderBy('updatedAt', descending: true).limit(500).get();
    return snapshot.docs.map((doc) {
      final data = doc.data();
      return <String, dynamic>{
        ...data,
        'id': doc.id,
        'categoryId': data['categoryId'] ?? data['category_id'],
        'categoryName': data['categoryName'] ?? data['category_name'] ?? 'General',
        'tagIds': (data['tagIds'] ?? data['tags'] ?? const <dynamic>[]).toList(),
        'authorName': data['authorName'] ?? '',
        'publisherName': data['publisherName'] ?? '',
      };
    }).toList(growable: false);
  }

  Future<List<Map<String, dynamic>>> loadCategories() async {
    await _adminAccess.requireAdmin();
    final snapshot = await _db.collection('categories').orderBy('order').limit(300).get();
    return snapshot.docs.map((doc) => <String, dynamic>{...doc.data(), 'id': int.tryParse(doc.id) ?? doc.id}).toList(growable: false);
  }

  Future<List<Map<String, dynamic>>> loadTags() async {
    await _adminAccess.requireAdmin();
    final snapshot = await _db.collection('tags').orderBy('name').limit(500).get();
    return snapshot.docs.map((doc) => <String, dynamic>{...doc.data(), 'id': int.tryParse(doc.id) ?? doc.id}).toList(growable: false);
  }

  Future<Uint8List?> loadCoverImage(String articleId) async {
    _validateArticleId(articleId);
    await _adminAccess.requireAdmin();
    final snapshot = await _db.collection('news').doc(articleId).collection('images').doc('cover').get();
    final bytes = snapshot.data()?['data'];
    if (bytes == null) return null;
    if (bytes is! Uint8List || !FirebaseContentRepository.isValidImageData(bytes, snapshot.data()?['contentType']?.toString() ?? 'image/jpeg')) {
      throw const FormatException('The stored article image is invalid.');
    }
    return bytes;
  }

  Future<void> saveCoverImage({required String articleId, required Uint8List bytes}) async {
    _validateArticleId(articleId);
    await _adminAccess.requireAdmin();
    final contentType = _contentType(bytes);
    if (contentType == null || bytes.isEmpty || bytes.length > maxFirestoreImageBytes) {
      throw const AdminContentOperationUnavailable('The image must be a valid JPEG, PNG or WebP file smaller than 900 KiB.');
    }
    final articleRef = _db.collection('news').doc(articleId);
    final article = await articleRef.get();
    if (!article.exists) throw const AdminContentOperationUnavailable('Save the article before uploading its image.');
    final batch = _db.batch();
    batch.set(articleRef.collection('images').doc('cover'), {
      'data': bytes,
      'contentType': contentType,
      'size': bytes.length,
      'updatedAt': FieldValue.serverTimestamp(),
    });
    batch.update(articleRef, {
      'imageContentType': contentType,
      'imageUpdatedAt': FieldValue.serverTimestamp(),
      'hasCoverImage': true,
      'updatedAt': FieldValue.serverTimestamp(),
      'updatedBy': _firebaseAuth.currentUser!.uid,
    });
    await batch.commit();
    await _audit('cover_image_upload', 'news', articleId, {'size': bytes.length, 'contentType': contentType});
  }

  Future<void> deleteCoverImage(String articleId) async {
    _validateArticleId(articleId);
    await _adminAccess.requireAdmin();
    final articleRef = _db.collection('news').doc(articleId);
    final batch = _db.batch();
    batch.delete(articleRef.collection('images').doc('cover'));
    batch.update(articleRef, {
      'imageContentType': FieldValue.delete(),
      'imageUpdatedAt': FieldValue.delete(),
      'hasCoverImage': false,
      'updatedAt': FieldValue.serverTimestamp(),
      'updatedBy': _firebaseAuth.currentUser!.uid,
    });
    await batch.commit();
    await _audit('cover_image_delete', 'news', articleId, const {});
  }

  static Future<Uint8List> prepareImageBytes(Uint8List sourceBytes) => compute(_compressImageForFirestore, sourceBytes);

  Future<String> saveNews(Map<String, dynamic> data) async {
    final role = await _adminAccess.requireAdmin();
    final rawId = data['id'];
    if (rawId != null && rawId is! String) throw const FormatException('Article ID is invalid.');
    final id = rawId == null ? _db.collection('news').doc().id : rawId.toString();
    _validateArticleId(id);
    final title = (data['title'] ?? '').toString().trim();
    final slug = (data['slug'] ?? '').toString().trim();
    final content = _sanitizeRichText((data['content'] ?? '').toString());
    final summary = _sanitizeRichText((data['summary'] ?? '').toString());
    final status = (data['status'] ?? 'draft').toString();
    if (title.isEmpty || title.length > 180 || slug.isEmpty || slug.length > 220 || content.length > 150000 || summary.length > 5000 || !const {'draft', 'published', 'archived'}.contains(status)) {
      throw const FormatException('Article fields are invalid or exceed their allowed limits.');
    }
    final slugMatches = await _db.collection('news').where('slug', isEqualTo: slug).limit(3).get();
    if (slugMatches.docs.any((doc) => doc.id != (rawId?.toString() ?? ''))) {
      throw const FormatException('An article with this slug already exists.');
    }
    if (utf8.encode(content).length > 700 * 1024) {
      throw const FormatException('Article content is too large for a single Firestore document.');
    }
    final categoryId = data['categoryId'];
    final categorySnapshot = categoryId == null ? null : await _db.collection('categories').doc(categoryId.toString()).get();
    if (categorySnapshot == null || !categorySnapshot.exists || categorySnapshot.data()?['isActive'] == false) {
      throw const AdminContentOperationUnavailable('Choose an active category.');
    }
    final tagIds = (data['tagIds'] as List? ?? const []).map((v) => v.toString()).toList(growable: false);
    if (tagIds.length > 30) throw const FormatException('Too many tags were selected.');
    if (tagIds.isNotEmpty) {
      final tagSnapshots = await Future.wait(tagIds.map((tagId) => _db.collection('tags').doc(tagId).get()));
      if (tagSnapshots.any((snapshot) => !snapshot.exists)) {
        throw const AdminContentOperationUnavailable('One or more selected tags no longer exist. Refresh the tag list.');
      }
    }
    final ref = _db.collection('news').doc(id);
    final existing = await ref.get();
    final uid = _firebaseAuth.currentUser!.uid;
    final payload = <String, dynamic>{
      'id': id,
      'title': title,
      'slug': slug,
      'summary': summary,
      'content': content,
      'status': status,
      'categoryId': int.tryParse(categoryId.toString()) ?? categoryId,
      'categoryName': categorySnapshot.data()?['name'] ?? 'General',
      'tagIds': tagIds.map((v) => int.tryParse(v) ?? v).toList(),
      'authorName': (data['authorName'] ?? '').toString(),
      'publisherName': (data['publisherName'] ?? '').toString(),
      'searchTokens': _searchTokens('$title $summary'),
      'updatedAt': FieldValue.serverTimestamp(),
      if (!existing.exists) 'createdAt': FieldValue.serverTimestamp(),
      if (!existing.exists) 'authorUid': uid,
      if (status == 'published') 'publishedAt': existing.data()?['publishedAt'] ?? FieldValue.serverTimestamp(),
      'updatedBy': uid,
      'editorRole': role,
    };
    await ref.set(payload, SetOptions(merge: true));
    await _audit(existing.exists ? 'article_update' : 'article_create', 'news', id, {'status': status});
    return id;
  }

  Future<void> updateNewsStatus(String articleId, String status) async {
    _validateArticleId(articleId);
    await _adminAccess.requireAdmin();
    if (!const {'draft', 'published', 'archived'}.contains(status)) throw ArgumentError.value(status, 'status');
    await _db.collection('news').doc(articleId).update({
      'status': status,
      'publishedAt': status == 'published' ? FieldValue.serverTimestamp() : FieldValue.delete(),
      'updatedAt': FieldValue.serverTimestamp(),
      'updatedBy': _firebaseAuth.currentUser!.uid,
    });
    await _audit('article_status_change', 'news', articleId, {'status': status});
  }

  Future<void> saveCategory(Map<String, dynamic> data) async {
    await _adminAccess.requireAdmin();
    final name = (data['name'] ?? '').toString().trim();
    final slug = (data['slug'] ?? name).toString().trim();
    if (name.isEmpty || name.length > 80 || slug.isEmpty || slug.length > 100) throw const FormatException('Category name or slug is invalid.');
    final active = data['isActive'] ?? data['is_active'] ?? true;
    if (active is! bool) throw const FormatException('Category active state must be boolean.');
    final id = data['id']?.toString() ?? DateTime.now().microsecondsSinceEpoch.toString();
    await _db.collection('categories').doc(id).set({
      'id': int.tryParse(id) ?? id,
      'name': name,
      'slug': slug,
      'isActive': active,
      'order': data['order'] is int ? data['order'] : 0,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
    await _audit('category_save', 'categories', id, {'name': name});
  }

  Future<void> deleteCategory(String categoryId) async {
    await _adminAccess.requireAdmin(superAdminOnly: true);
    final numericId = int.tryParse(categoryId);
    final usedNumeric = numericId == null ? null : await _db.collection('news').where('categoryId', isEqualTo: numericId).limit(1).get();
    final usedString = await _db.collection('news').where('categoryId', isEqualTo: categoryId).limit(1).get();
    if ((usedNumeric?.docs.isNotEmpty ?? false) || usedString.docs.isNotEmpty) {
      throw const AdminContentOperationUnavailable('This category is used by articles. Deactivate it instead of deleting it.');
    }
    await _db.collection('categories').doc(categoryId).delete();
    await _audit('category_delete', 'categories', categoryId, const {});
  }

  Future<String> saveTag(Map<String, dynamic> data) async {
    await _adminAccess.requireAdmin();
    final name = (data['name'] ?? '').toString().trim();
    final slug = (data['slug'] ?? name).toString().trim();
    if (name.isEmpty || name.length > 60 || slug.isEmpty || slug.length > 80) throw const FormatException('Tag name or slug is invalid.');
    final id = data['id']?.toString() ?? DateTime.now().microsecondsSinceEpoch.toString();
    await _db.collection('tags').doc(id).set({
      'id': int.tryParse(id) ?? id,
      'name': name,
      'slug': slug,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
    await _audit('tag_save', 'tags', id, {'name': name});
    return id;
  }

  Future<bool> deleteNews(String articleId) async {
    _validateArticleId(articleId);
    await _adminAccess.requireAdmin(superAdminOnly: true);
    final ref = _db.collection('news').doc(articleId);
    final image = ref.collection('images').doc('cover');
    final batch = _db.batch();
    batch.delete(image);
    batch.delete(ref);
    await batch.commit();
    await _audit('article_delete', 'news', articleId, const {});
    return false;
  }

  static List<String> _searchTokens(String text) => text.toLowerCase()
      .replaceAll(RegExp(r'[^\p{L}\p{M}\p{N}]+', unicode: true), ' ')
      .trim().split(RegExp(r'\s+'))
      .where((value) => value.length > 1).take(30).toSet().toList();

  static String _sanitizeRichText(String value) {
    var clean = value.replaceAll(RegExp(r'<(script|style|iframe|object|embed)[^>]*>[\s\S]*?</\1\s*>', caseSensitive: false), '');
    clean = clean.replaceAll(RegExp(r'\s+on[a-z]+\s*=\s*(["\x27]).*?\1', caseSensitive: false, dotAll: true), '');
    clean = clean.replaceAll(RegExp(r'(href|src)\s*=\s*(["\x27])\s*javascript:[^"\x27]*\2', caseSensitive: false), r'$1="#"');
    return clean;
  }
  static String? _contentType(Uint8List bytes) {
    if (bytes.length >= 3 && bytes[0] == 0xff && bytes[1] == 0xd8 && bytes[2] == 0xff) return 'image/jpeg';
    if (bytes.length >= 8 && bytes.take(8).toList().toString() == [137,80,78,71,13,10,26,10].toString()) return 'image/png';
    if (bytes.length >= 12 && String.fromCharCodes(bytes.sublist(0,4)) == 'RIFF' && String.fromCharCodes(bytes.sublist(8,12)) == 'WEBP') return 'image/webp';
    return null;
  }
  void _validateArticleId(String id) {
    if (!RegExp(r'^[A-Za-z0-9_-]{1,128}$').hasMatch(id)) throw const FormatException('Article ID is invalid.');
  }
}

Uint8List _compressImageForFirestore(Uint8List sourceBytes) {
  final decoded = image.decodeImage(sourceBytes);
  if (decoded == null || decoded.width <= 0 || decoded.height <= 0 || decoded.width * decoded.height > 40_000_000) {
    throw const FormatException('The selected file is not a supported image.');
  }
  for (final maxDimension in [2000, 1600, 1280, 1024, 800, 640]) {
    final resized = decoded.width <= maxDimension && decoded.height <= maxDimension
        ? decoded
        : (decoded.width >= decoded.height
            ? image.copyResize(decoded, width: maxDimension)
            : image.copyResize(decoded, height: maxDimension));
    for (final quality in [82, 72, 62, 52, 42, 32, 24]) {
      final bytes = Uint8List.fromList(image.encodeJpg(resized, quality: quality));
      if (bytes.isNotEmpty && bytes.length <= AdminContentService.maxFirestoreImageBytes && bytes.length >= 3 && bytes[0] == 0xff && bytes[1] == 0xd8 && bytes[2] == 0xff) return bytes;
    }
  }
  throw const FormatException('This image cannot fit within Firestore’s safe document-size limit. Choose a smaller image.');
}
