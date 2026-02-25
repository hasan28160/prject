import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/firebase/providers.dart';
import 'activity_model.dart';

final myActivitiesProvider = StreamProvider<List<ActivityModel>>((ref) {
  final user = ref.watch(firebaseAuthProvider).currentUser;
  if (user == null) {
    return const Stream.empty();
  }

  final db = ref.watch(firestoreProvider);

  return db
      .collection('activities')
      .where('userId', isEqualTo: user.uid)
      .orderBy('startTime', descending: true)
      .limit(50)
      .snapshots()
      .map((snap) => snap.docs.map(ActivityModel.fromDoc).toList());
});
