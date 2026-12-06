import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

/// Client-side guard for a better UX. Firestore Security Rules remain the
/// actual authorization boundary and repeat every privileged check.
class FirestoreAdminAccess {
  FirestoreAdminAccess({FirebaseAuth? auth, FirebaseFirestore? firestore})
    : _auth = auth ?? FirebaseAuth.instance,
      _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;

  Future<String> requireAdmin({bool superAdminOnly = false}) async {
    final user = _auth.currentUser;
    if (user == null || !user.emailVerified) {
      throw StateError('A verified administrator account is required.');
    }
    final token = await user.getIdTokenResult(true);
    final claim = token.claims?['role']?.toString();
    if (claim != 'superadmin' && claim != 'editor') {
      throw StateError('Your account is not authorized for this action.');
    }
    if (superAdminOnly && claim != 'superadmin') {
      throw StateError('Only the Super Admin can perform this action.');
    }
    final role = await _firestore.collection('adminRoles').doc(user.uid).get();
    if (!role.exists || role.data()?['role'] != claim || role.data()?['active'] == false) {
      throw StateError('Your administrator role is not active.');
    }
    return claim!;
  }
}
