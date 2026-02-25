import 'package:cloud_firestore/cloud_firestore.dart';

class ActivityModel {
  final String id;
  final String userId;
  final String type; // run/walk/cycle
  final DateTime startTime;
  final DateTime endTime;
  final int durationSec;
  final double distanceMeters;
  final int? avgPaceSecPerKm;
  final String encodedPolyline;
  final Map<String, dynamic> bbox;

  ActivityModel({
    required this.id,
    required this.userId,
    required this.type,
    required this.startTime,
    required this.endTime,
    required this.durationSec,
    required this.distanceMeters,
    required this.avgPaceSecPerKm,
    required this.encodedPolyline,
    required this.bbox,
  });

  factory ActivityModel.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data()!;
    return ActivityModel(
      id: doc.id,
      userId: (d['userId'] ?? '') as String,
      type: (d['type'] ?? 'run') as String,
      startTime: (d['startTime'] as Timestamp).toDate(),
      endTime: (d['endTime'] as Timestamp).toDate(),
      durationSec: (d['durationSec'] ?? 0) as int,
      distanceMeters: (d['distanceMeters'] ?? 0).toDouble(),
      avgPaceSecPerKm: d['avgPaceSecPerKm'] == null
          ? null
          : (d['avgPaceSecPerKm'] as int),
      encodedPolyline: (d['encodedPolyline'] ?? '') as String,
      bbox: (d['bbox'] ?? <String, dynamic>{}) as Map<String, dynamic>,
    );
  }
}
