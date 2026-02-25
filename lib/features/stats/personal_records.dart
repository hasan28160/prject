import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/firebase/providers.dart';

class PersonalRecords {
  final double lifetimeKm;
  final double? longestKm;
  final DateTime? longestDate;

  final int? fastestPaceSecPerKm; // smaller = faster
  final DateTime? fastestDate;

  final int activitiesCount;

  const PersonalRecords({
    required this.lifetimeKm,
    required this.longestKm,
    required this.longestDate,
    required this.fastestPaceSecPerKm,
    required this.fastestDate,
    required this.activitiesCount,
  });
}

final personalRecordsProvider = FutureProvider<PersonalRecords>((ref) async {
  final user = ref.watch(firebaseAuthProvider).currentUser;
  if (user == null) {
    return const PersonalRecords(
      lifetimeKm: 0,
      longestKm: null,
      longestDate: null,
      fastestPaceSecPerKm: null,
      fastestDate: null,
      activitiesCount: 0,
    );
  }

  final db = ref.watch(firestoreProvider);

  // NOTE: Firestore has no server-side "sum/max/min" here (without extra setup),
  // so we fetch and compute locally.
  // Increase this limit if you have many activities.
  final snap = await db
      .collection('activities')
      .where('userId', isEqualTo: user.uid)
      .orderBy('startTime', descending: true)
      .limit(500)
      .get();

  double totalMeters = 0;
  double? longestMeters;
  DateTime? longestDate;

  int? fastestPace; // smallest
  DateTime? fastestDate;

  for (final doc in snap.docs) {
    final d = doc.data();

    final meters = (d['distanceMeters'] ?? 0).toDouble();
    totalMeters += meters;

    // Longest
    if (longestMeters == null || meters > longestMeters) {
      longestMeters = meters;
      longestDate = (d['startTime'] as Timestamp?)?.toDate();
    }

    // Fastest avg pace (lower is faster) — ignore null
    final pace = d['avgPaceSecPerKm'];
    if (pace != null) {
      final p = (pace as num).toInt();
      if (fastestPace == null || p < fastestPace!) {
        fastestPace = p;
        fastestDate = (d['startTime'] as Timestamp?)?.toDate();
      }
    }
  }

  return PersonalRecords(
    lifetimeKm: totalMeters / 1000.0,
    longestKm: longestMeters == null ? null : (longestMeters / 1000.0),
    longestDate: longestDate,
    fastestPaceSecPerKm: fastestPace,
    fastestDate: fastestDate,
    activitiesCount: snap.docs.length,
  );
});

class PersonalRecordsSection extends ConsumerWidget {
  const PersonalRecordsSection({super.key});

  String _fmtDate(DateTime? d) {
    if (d == null) return '--';
    final y = d.year.toString().padLeft(4, '0');
    final m = d.month.toString().padLeft(2, '0');
    final day = d.day.toString().padLeft(2, '0');
    return '$y-$m-$day';
  }

  String _fmtPace(int? secPerKm) {
    if (secPerKm == null) return '--';
    final m = secPerKm ~/ 60;
    final s = secPerKm % 60;
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}/km';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(personalRecordsProvider);

    return async.when(
      loading: () => const Padding(
        padding: EdgeInsets.symmetric(vertical: 12),
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (e, _) => Padding(
        padding: const EdgeInsets.all(12),
        child: Text('Error loading personal records: $e'),
      ),
      data: (pr) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Personal Records',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 10),

            Row(
              children: [
                Expanded(
                  child: _PRCard(
                    title: 'Lifetime',
                    value: '${pr.lifetimeKm.toStringAsFixed(1)} km',
                    subtitle: '${pr.activitiesCount} activities',
                    icon: Icons.all_inclusive,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _PRCard(
                    title: 'Longest',
                    value: pr.longestKm == null
                        ? '--'
                        : '${pr.longestKm!.toStringAsFixed(2)} km',
                    subtitle: _fmtDate(pr.longestDate),
                    icon: Icons.straighten,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            _PRCard(
              title: 'Fastest Pace',
              value: _fmtPace(pr.fastestPaceSecPerKm),
              subtitle: _fmtDate(pr.fastestDate),
              icon: Icons.speed,
              fullWidth: true,
            ),
          ],
        );
      },
    );
  }
}

class _PRCard extends StatelessWidget {
  final String title;
  final String value;
  final String subtitle;
  final IconData icon;
  final bool fullWidth;

  const _PRCard({
    required this.title,
    required this.value,
    required this.subtitle,
    required this.icon,
    this.fullWidth = false,
  });

  @override
  Widget build(BuildContext context) {
    final card = Card(
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Icon(icon, size: 28),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: Theme.of(context).textTheme.labelLarge),
                  const SizedBox(height: 4),
                  Text(value, style: Theme.of(context).textTheme.titleLarge),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: Theme.of(context).textTheme.labelMedium,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );

    if (fullWidth) return card;
    return card;
  }
}
