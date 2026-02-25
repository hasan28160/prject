import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/firebase/providers.dart';
import 'personal_records.dart'; // ✅ ADD THIS

final weeklyStatsProvider = FutureProvider<Map<int, double>>((ref) async {
  final user = ref.watch(firebaseAuthProvider).currentUser;
  if (user == null) return {};

  final db = ref.watch(firestoreProvider);

  final now = DateTime.now();

  /// Start from Monday
  final startOfWeek = now.subtract(Duration(days: now.weekday - 1));
  final start = DateTime(startOfWeek.year, startOfWeek.month, startOfWeek.day);

  final snap = await db
      .collection('activities')
      .where('userId', isEqualTo: user.uid)
      .where('startTime', isGreaterThanOrEqualTo: Timestamp.fromDate(start))
      .orderBy('startTime') // ✅ important for range queries
      .get();

  /// Map weekday -> km
  final Map<int, double> data = {
    1: 0, // Mon
    2: 0,
    3: 0,
    4: 0,
    5: 0,
    6: 0,
    7: 0, // Sun
  };

  for (final doc in snap.docs) {
    final d = doc.data();
    final ts = (d['startTime'] as Timestamp).toDate();
    final meters = (d['distanceMeters'] ?? 0).toDouble();

    data[ts.weekday] = data[ts.weekday]! + (meters / 1000.0);
  }

  return data;
});

class WeeklyStatsScreen extends ConsumerWidget {
  const WeeklyStatsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(weeklyStatsProvider);

    return async.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('Error: $e')),
      data: (data) {
        final totalKm = data.values.fold<double>(0, (sum, v) => sum + v);

        return SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              // ✅ PERSONAL RECORDS (NEW)
              const PersonalRecordsSection(),
              const SizedBox(height: 20),

              //////////////////////////////////////////////////////
              /// TOTAL CARD
              //////////////////////////////////////////////////////
              Card(
                elevation: 4,
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    children: [
                      const Text(
                        "This Week",
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        "${totalKm.toStringAsFixed(2)} km",
                        style: const TextStyle(
                          fontSize: 36,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 20),

              //////////////////////////////////////////////////////
              /// BAR CHART
              //////////////////////////////////////////////////////
              SizedBox(
                height: 320, // ✅ fixed height so scroll works properly
                child: BarChart(
                  BarChartData(
                    gridData: FlGridData(show: true),
                    borderData: FlBorderData(show: false),
                    titlesData: FlTitlesData(
                      rightTitles: AxisTitles(
                        sideTitles: SideTitles(showTitles: false),
                      ),
                      topTitles: AxisTitles(
                        sideTitles: SideTitles(showTitles: false),
                      ),
                      leftTitles: AxisTitles(
                        sideTitles: SideTitles(showTitles: true),
                      ),
                      bottomTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          getTitlesWidget: (value, meta) {
                            const days = [
                              '',
                              'M',
                              'T',
                              'W',
                              'T',
                              'F',
                              'S',
                              'S',
                            ];
                            final i = value.toInt();
                            if (i < 0 || i >= days.length) {
                              return const SizedBox.shrink();
                            }
                            return Text(days[i]);
                          },
                        ),
                      ),
                    ),
                    barGroups: List.generate(7, (i) {
                      final day = i + 1;
                      final km = data[day] ?? 0;

                      return BarChartGroupData(
                        x: day,
                        barRods: [
                          BarChartRodData(
                            toY: km,
                            width: 18,
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ],
                      );
                    }),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
