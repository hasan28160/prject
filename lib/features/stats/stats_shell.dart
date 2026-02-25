import 'package:flutter/material.dart';

import '../history/history_screen.dart';
import 'weekly_stats_screen.dart'; // ✅ adjust if your file/class name differs

class StatsShell extends StatelessWidget {
  const StatsShell({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Stats'),
          bottom: const TabBar(
            tabs: [
              Tab(icon: Icon(Icons.calendar_view_week), text: 'Weekly'),
              Tab(icon: Icon(Icons.history), text: 'History'),
            ],
          ),
        ),
        body: const TabBarView(
          children: [
            WeeklyStatsScreen(), // ✅ your existing weekly stats screen
            HistoryScreen(), // ✅ new history screen
          ],
        ),
      ),
    );
  }
}
