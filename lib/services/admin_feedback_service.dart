import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'firestore_admin_access.dart';

class AdminFeedbackItem {
  const AdminFeedbackItem({
    required this.id,
    required this.name,
    required this.email,
    required this.category,
    required this.message,
    this.status = 'open',
    required this.createdAt,
  });

  final String id;
  final String name;
  final String email;
  final String category;
  final String message;
  final String status;
  final DateTime? createdAt;
}

class AdminFeedbackService {
  AdminFeedbackService({
    FirebaseFirestore? firestore,
    FirebaseAuth? auth,
    FirestoreAdminAccess? access,
    Object? client,
    String? baseUrl,
    Future<String?> Function()? idTokenProvider,
  }) : _firestore = firestore, _auth = auth, _access = access;

  final FirebaseFirestore? _firestore;
  final FirebaseAuth? _auth;
  final FirestoreAdminAccess? _access;
  FirebaseFirestore get _db => _firestore ?? FirebaseFirestore.instance;
  FirebaseAuth get _firebaseAuth => _auth ?? FirebaseAuth.instance;
  FirestoreAdminAccess get _adminAccess => _access ?? FirestoreAdminAccess(auth: _auth, firestore: _firestore);

  Future<List<AdminFeedbackItem>> loadFeedback({String? status, String? search}) async {
    await _adminAccess.requireAdmin();
    Query<Map<String, dynamic>> query = _db.collection('feedback');
    if (status != null && status.isNotEmpty && status != 'all') {
      query = query.where('status', isEqualTo: status);
    }
    final snapshot = await query.orderBy('createdAt', descending: true).limit(200).get();
    final term = search?.trim().toLowerCase() ?? '';
    return snapshot.docs.map((doc) {
      final data = doc.data();
      final created = data['createdAt'];
      return AdminFeedbackItem(
        id: doc.id,
        name: data['name']?.toString() ?? '',
        email: data['email']?.toString() ?? '',
        category: data['category']?.toString() ?? '',
        message: data['message']?.toString() ?? '',
        status: data['status']?.toString() ?? 'open',
        createdAt: created is Timestamp ? created.toDate() : DateTime.tryParse('$created'),
      );
    }).where((item) => term.isEmpty || '${item.name} ${item.email} ${item.category} ${item.message}'.toLowerCase().contains(term)).toList(growable: false);
  }

  Future<List<AdminFeedbackItem>> loadOpenFeedback() => loadFeedback(status: 'open');

  Future<void> reviewFeedback({required String id, required String status}) async {
    await _adminAccess.requireAdmin();
    if (!const {'open', 'reviewed', 'resolved', 'archived'}.contains(status)) {
      throw ArgumentError.value(status, 'status', 'Unsupported feedback status');
    }
    await _db.collection('feedback').doc(id).update({
      'status': status,
      'reviewedBy': _firebaseAuth.currentUser!.uid,
      'reviewedAt': FieldValue.serverTimestamp(),
    });
    try {
      final role = await _adminAccess.requireAdmin();
      await _db.collection('auditLogs').add({
        'actorUid': _firebaseAuth.currentUser!.uid, 'actorRole': role,
        'action': 'feedback_review', 'entityType': 'feedback', 'entityId': id,
        'details': {'status': status}, 'createdAt': FieldValue.serverTimestamp(),
      });
    } catch (_) {}
  }
}
