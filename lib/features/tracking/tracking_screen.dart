import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import 'tracking_controller.dart';

class TrackingScreen extends ConsumerStatefulWidget {
  const TrackingScreen({super.key});

  @override
  ConsumerState<TrackingScreen> createState() => _TrackingScreenState();
}

class _TrackingScreenState extends ConsumerState<TrackingScreen> {
  GoogleMapController? _map;
  String activityType = 'run';

  /// ✅ Ask permission immediately when screen opens
  @override
  void initState() {
    super.initState();

    Future.microtask(() {
      ref.read(trackingControllerProvider.notifier).ensureLocationReady();
    });
  }

  /// ✅ Auto camera movement (STRAVA style)
  void _moveCamera(LatLng pos) {
    if (_map == null) return;

    _map!.animateCamera(
      CameraUpdate.newCameraPosition(
        CameraPosition(target: pos, zoom: 17, tilt: 45),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final st = ref.watch(trackingControllerProvider);
    final ctrl = ref.read(trackingControllerProvider.notifier);

    final polylinePoints = st.points.map((p) => p.toLatLng()).toList();

    /// ✅ AUTO FOLLOW USER
    if (st.isRecording && st.points.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _moveCamera(st.points.last.toLatLng());
      });
    }

    final polylines = <Polyline>{
      if (polylinePoints.length >= 2)
        Polyline(
          polylineId: const PolylineId('route'),
          points: polylinePoints,
          width: 6,
        ),
    };

    final markers = <Marker>{
      if (st.points.isNotEmpty)
        Marker(
          markerId: const MarkerId('start'),
          position: st.points.first.toLatLng(),
        ),
      if (st.points.length >= 2)
        Marker(
          markerId: const MarkerId('end'),
          position: st.points.last.toLatLng(),
        ),
    };

    final center = st.points.isNotEmpty
        ? st.points.last.toLatLng()
        : const LatLng(23.8103, 90.4125); // fallback

    return Scaffold(
      appBar: AppBar(
        title: const Text('Track'),
        actions: [
          if (!st.isRecording)
            DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: activityType,
                items: const [
                  DropdownMenuItem(value: 'run', child: Text('Run')),
                  DropdownMenuItem(value: 'walk', child: Text('Walk')),
                  DropdownMenuItem(value: 'cycle', child: Text('Cycle')),
                ],
                onChanged: (v) => setState(() => activityType = v ?? 'run'),
              ),
            ),
          const SizedBox(width: 12),
        ],
      ),
      body: Column(
        children: [
          // ✅ STRAVA STYLE AUTO PAUSED BANNER
          _AutoPausedBanner(visible: st.isRecording && st.isPaused),

          Expanded(
            child: GoogleMap(
              initialCameraPosition: CameraPosition(target: center, zoom: 16),

              /// ⭐ Important flags
              myLocationEnabled: true,
              myLocationButtonEnabled: true,
              zoomControlsEnabled: false,
              compassEnabled: true,

              polylines: polylines,
              markers: markers,

              onMapCreated: (c) => _map = c,
              onTap: (_) => FocusScope.of(context).unfocus(),
            ),
          ),

          _StatsBar(
            seconds: st.activeSeconds,
            distanceMeters: st.distanceMeters,
            error: st.error,
          ),

          const SizedBox(height: 8),

          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: _Controls(
              isRecording: st.isRecording,
              isPaused: st.isPaused,

              /// ✅ FIXED START
              onStart: () async {
                await ctrl.start();

                final newState = ref.read(trackingControllerProvider);

                if (newState.points.isNotEmpty && _map != null) {
                  _moveCamera(newState.points.last.toLatLng());
                }
              },

              onPause: ctrl.pause,
              onResume: ctrl.resume,
              onDiscard: () async => ctrl.discard(),

              onStopSave: () async {
                final id = await ctrl.stopAndSave(type: activityType);

                if (id != null && context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Activity saved ✅')),
                  );
                }
              },
            ),
          ),
        ],
      ),
    );
  }
}

////////////////////////////////////////////////////////////
/// STATS BAR
////////////////////////////////////////////////////////////

class _AutoPausedBanner extends StatelessWidget {
  final bool visible;
  const _AutoPausedBanner({required this.visible});

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 250),
      switchInCurve: Curves.easeOut,
      switchOutCurve: Curves.easeIn,
      transitionBuilder: (child, anim) {
        // Slide down + fade
        final slide = Tween<Offset>(
          begin: const Offset(0, -0.6),
          end: Offset.zero,
        ).animate(anim);

        return FadeTransition(
          opacity: anim,
          child: SlideTransition(position: slide, child: child),
        );
      },
      child: visible
          ? Container(
              key: const ValueKey('autoPausedBanner'),
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              color: Colors.black,
              child: const Row(
                children: [
                  Icon(Icons.pause_circle_filled, color: Colors.white),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      "AUTO PAUSED — Start moving to resume",
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.6,
                      ),
                    ),
                  ),
                ],
              ),
            )
          : const SizedBox(
              key: ValueKey('autoPausedHidden'),
              height: 0,
              width: double.infinity,
            ),
    );
  }
}

class _StatsBar extends StatelessWidget {
  final int seconds;
  final double distanceMeters;
  final String? error;

  const _StatsBar({
    required this.seconds,
    required this.distanceMeters,
    required this.error,
  });

  @override
  Widget build(BuildContext context) {
    final km = distanceMeters / 1000.0;
    final pace = km > 0.01 ? (seconds / km) : null;

    String fmtTime(int s) {
      final h = s ~/ 3600;
      final m = (s % 3600) ~/ 60;
      final sec = s % 60;

      if (h > 0) {
        return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}:${sec.toString().padLeft(2, '0')}';
      }
      return '${m.toString().padLeft(2, '0')}:${sec.toString().padLeft(2, '0')}';
    }

    String fmtPace(double secPerKm) {
      final m = secPerKm ~/ 60;
      final s = (secPerKm % 60).round();
      return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}/km';
    }

    return Material(
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: _StatTile(label: 'Time', value: fmtTime(seconds)),
                ),
                Expanded(
                  child: _StatTile(
                    label: 'Distance',
                    value: '${km.toStringAsFixed(2)} km',
                  ),
                ),
                Expanded(
                  child: _StatTile(
                    label: 'Pace',
                    value: pace == null ? '--' : fmtPace(pace),
                  ),
                ),
              ],
            ),
            if (error != null) ...[
              const SizedBox(height: 6),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  final String label;
  final String value;

  const _StatTile({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(value, style: Theme.of(context).textTheme.titleLarge),
        Text(label, style: Theme.of(context).textTheme.labelMedium),
      ],
    );
  }
}

////////////////////////////////////////////////////////////
/// CONTROLS
////////////////////////////////////////////////////////////

class _Controls extends StatelessWidget {
  final bool isRecording;
  final bool isPaused;
  final VoidCallback onStart;
  final VoidCallback onPause;
  final VoidCallback onResume;
  final VoidCallback onDiscard;
  final VoidCallback onStopSave;

  const _Controls({
    required this.isRecording,
    required this.isPaused,
    required this.onStart,
    required this.onPause,
    required this.onResume,
    required this.onDiscard,
    required this.onStopSave,
  });

  @override
  Widget build(BuildContext context) {
    if (!isRecording) {
      return Row(
        children: [
          Expanded(
            child: FilledButton.icon(
              onPressed: onStart,
              icon: const Icon(Icons.play_arrow),
              label: const Text('Start'),
            ),
          ),
        ],
      );
    }

    return Row(
      children: [
        Expanded(
          child: OutlinedButton.icon(
            onPressed: onDiscard,
            icon: const Icon(Icons.delete_outline),
            label: const Text('Discard'),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: isPaused
              ? FilledButton.icon(
                  onPressed: onResume,
                  icon: const Icon(Icons.play_arrow),
                  label: const Text('Resume'),
                )
              : FilledButton.tonalIcon(
                  onPressed: onPause,
                  icon: const Icon(Icons.pause),
                  label: const Text('Pause'),
                ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: FilledButton.icon(
            onPressed: onStopSave,
            icon: const Icon(Icons.stop),
            label: const Text('Stop & Save'),
          ),
        ),
      ],
    );
  }
}
