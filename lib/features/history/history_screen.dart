import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'activity_detail_screen.dart';
import 'history_providers.dart';

class HistoryScreen extends ConsumerWidget {
  const HistoryScreen({super.key});

  String _titleForType(String type) {
    switch (type) {
      case 'walk':
        return 'Walk';
      case 'cycle':
        return 'Cycle';
      default:
        return 'Run';
    }
  }

  String _fmtTime(DateTime dt) {
    // Simple: 2026-02-13 18:20
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    return '$y-$m-$d $hh:$mm';
  }

  String _fmtDuration(int sec) {
    final h = sec ~/ 3600;
    final m = (sec % 3600) ~/ 60;
    final s = sec % 60;
    if (h > 0) return '${h}h ${m}m ${s}s';
    return '${m}m ${s}s';
  }

  String _fmtPace(int? secPerKm) {
    if (secPerKm == null) return '--';
    final m = secPerKm ~/ 60;
    final s = secPerKm % 60;
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}/km';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(myActivitiesProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('History')),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Error: $e')),
        data: (items) {
          if (items.isEmpty) {
            return const Center(
              child: Text(
                'No activities yet.\nGo to Track → Start → Stop & Save',
              ),
            );
          }

          return ListView.separated(
            padding: const EdgeInsets.all(12),
            itemCount: items.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (context, i) {
              final a = items[i];
              final km = a.distanceMeters / 1000.0;

              return Card(
                elevation: 2,
                child: ListTile(
                  title: Text(_titleForType(a.type)),
                  subtitle: Text(
                    '${km.toStringAsFixed(2)} km • ${_fmtDuration(a.durationSec)} • ${_fmtPace(a.avgPaceSecPerKm)}\n${_fmtTime(a.startTime)}',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => ActivityDetailScreen(activity: a),
                      ),
                    );
                  },
                ),
              );
            },
          );
        },
      ),
    );
  }
}
