import 'package:google_maps_flutter/google_maps_flutter.dart';

class TrackPoint {
  final double lat;
  final double lng;
  final DateTime ts;

  TrackPoint({required this.lat, required this.lng, required this.ts});

  LatLng toLatLng() => LatLng(lat, lng);
}

class TrackingState {
  final bool isRecording;
  final bool isPaused;
  final DateTime? startedAt;
  final int activeSeconds;
  final double distanceMeters;
  final List<TrackPoint> points;
  final String? error;

  const TrackingState({
    required this.isRecording,
    required this.isPaused,
    required this.startedAt,
    required this.activeSeconds,
    required this.distanceMeters,
    required this.points,
    required this.error,
  });

  factory TrackingState.initial() => const TrackingState(
    isRecording: false,
    isPaused: false,
    startedAt: null,
    activeSeconds: 0,
    distanceMeters: 0,
    points: [],
    error: null,
  );

  TrackingState copyWith({
    bool? isRecording,
    bool? isPaused,
    DateTime? startedAt,
    int? activeSeconds,
    double? distanceMeters,
    List<TrackPoint>? points,
    String? error,
  }) {
    return TrackingState(
      isRecording: isRecording ?? this.isRecording,
      isPaused: isPaused ?? this.isPaused,
      startedAt: startedAt ?? this.startedAt,
      activeSeconds: activeSeconds ?? this.activeSeconds,
      distanceMeters: distanceMeters ?? this.distanceMeters,
      points: points ?? this.points,
      error: error,
    );
  }
}
