// lib/features/tracking/tracking_controller.dart

import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:polyline_codec/polyline_codec.dart';

import '../../core/firebase/providers.dart';
import '../../core/utils/haversine.dart';
import 'tracking_state.dart';
import 'package:flutter/services.dart';

final trackingControllerProvider =
    StateNotifierProvider<TrackingController, TrackingState>(
      (ref) => TrackingController(ref),
    );

class TrackingController extends StateNotifier<TrackingState> {
  TrackingController(this.ref) : super(TrackingState.initial());

  final Ref ref;

  StreamSubscription<Position>? _posSub;
  Timer? _timer;

  // ✅ AUTO-PAUSE counter (seconds of "stillness")
  int _stillSeconds = 0;

  Future<void> ensureLocationReady() async {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      throw Exception('Location services are disabled.');
    }

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied) {
      throw Exception('Location permission denied.');
    }
    if (permission == LocationPermission.deniedForever) {
      throw Exception(
        'Location permission denied forever. Enable it in Settings.',
      );
    }
  }

  Future<void> start() async {
    try {
      await ensureLocationReady();

      // ✅ reset auto-pause timer
      _stillSeconds = 0;

      // reset state
      state = TrackingState.initial().copyWith(
        isRecording: true,
        isPaused: false,
        startedAt: DateTime.now(),
        error: null,
      );

      // active seconds timer (pauses stop timer)
      _timer?.cancel();
      _timer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!state.isRecording || state.isPaused) return;
        state = state.copyWith(activeSeconds: state.activeSeconds + 1);
      });

      // GPS stream
      _posSub?.cancel();
      _posSub =
          Geolocator.getPositionStream(
            locationSettings: const LocationSettings(
              accuracy:
                  LocationAccuracy.bestForNavigation, // ✅ better for workouts
              distanceFilter: 1,
            ),
          ).listen(
            (pos) {
              if (!state.isRecording) return;

              // Optional: ignore very bad fixes (helps indoors)
              if (pos.accuracy > 25) return;

              final speed = pos.speed; // meters/sec

              // -------------------------------
              // ✅ AUTO PAUSE DETECTION
              // -------------------------------
              if (speed < 0.6) {
                _stillSeconds++;

                // pause after 5 seconds of no movement
                if (_stillSeconds >= 5 && !state.isPaused) {
                  HapticFeedback.mediumImpact();
                  state = state.copyWith(isPaused: true);
                }
              } else {
                _stillSeconds = 0;

                // resume automatically
                if (state.isPaused) {
                  HapticFeedback.lightImpact();
                  state = state.copyWith(isPaused: false);
                }
              }

              // -------------------------------
              // ✅ DO NOT RECORD POINTS WHILE PAUSED
              // -------------------------------
              if (state.isPaused) return;

              final newPoint = TrackPoint(
                lat: pos.latitude,
                lng: pos.longitude,
                ts: DateTime.now(),
              );

              final pts = List<TrackPoint>.from(state.points);
              double newDistance = state.distanceMeters;

              if (pts.isNotEmpty) {
                final last = pts.last;

                final d = haversineMeters(
                  last.lat,
                  last.lng,
                  newPoint.lat,
                  newPoint.lng,
                );

                // ✅ noise filter
                // - ignore tiny jitter (< 1.5m)
                // - ignore big jumps (> 80m)
                if (d >= 1.5 && d < 80) {
                  newDistance += d;
                }
              }

              pts.add(newPoint);

              state = state.copyWith(
                points: pts,
                distanceMeters: newDistance,
                error: null,
              );
            },
            onError: (e) {
              state = state.copyWith(error: e.toString());
            },
          );
    } catch (e) {
      state = state.copyWith(error: e.toString());
    }
  }

  void pause() {
    if (!state.isRecording) return;
    state = state.copyWith(isPaused: true);
  }

  void resume() {
    if (!state.isRecording) return;
    state = state.copyWith(isPaused: false);
  }

  Future<void> discard() async {
    await _stopStreams();
    state = TrackingState.initial();
  }

  Future<String?> stopAndSave({required String type}) async {
    if (!state.isRecording) return null;

    await _stopStreams();

    final user = ref.read(firebaseAuthProvider).currentUser;
    if (user == null) {
      state = state.copyWith(error: 'Not logged in.');
      return null;
    }

    if (state.points.length < 2) {
      state = state.copyWith(
        error: 'Not enough GPS points. Try again outdoors.',
      );
      return null;
    }

    final endTime = DateTime.now();
    final durationSec = state.activeSeconds;
    final distanceMeters = state.distanceMeters;

    // pace (sec/km)
    final paceSecPerKm = distanceMeters > 1
        ? (durationSec / (distanceMeters / 1000.0)).round()
        : null;

    // ✅ correct input type for polyline_codec (List<List<num>>)
    final encodedPolyline = PolylineCodec.encode(
      state.points.map((p) => <num>[p.lat, p.lng]).toList(),
    );

    // bbox
    double minLat = state.points.first.lat, maxLat = state.points.first.lat;
    double minLng = state.points.first.lng, maxLng = state.points.first.lng;
    for (final p in state.points) {
      if (p.lat < minLat) minLat = p.lat;
      if (p.lat > maxLat) maxLat = p.lat;
      if (p.lng < minLng) minLng = p.lng;
      if (p.lng > maxLng) maxLng = p.lng;
    }

    final db = ref.read(firestoreProvider);
    final doc = db.collection('activities').doc();

    await doc.set({
      'userId': user.uid,
      'type': type, // run/walk/cycle
      'startTime': Timestamp.fromDate(state.startedAt ?? endTime),
      'endTime': Timestamp.fromDate(endTime),
      'durationSec': durationSec,
      'distanceMeters': distanceMeters,
      'avgPaceSecPerKm': paceSecPerKm,
      'encodedPolyline': encodedPolyline,
      'bbox': {
        'minLat': minLat,
        'minLng': minLng,
        'maxLat': maxLat,
        'maxLng': maxLng,
      },
      'visibility': 'public',
      'createdAt': FieldValue.serverTimestamp(),
    });

    state = TrackingState.initial(); // ready for next activity
    return doc.id;
  }

  Future<void> _stopStreams() async {
    await _posSub?.cancel();
    _posSub = null;
    _timer?.cancel();
    _timer = null;

    _stillSeconds = 0;
    state = state.copyWith(isRecording: false, isPaused: false);
  }

  @override
  void dispose() {
    _posSub?.cancel();
    _timer?.cancel();
    super.dispose();
  }
}
