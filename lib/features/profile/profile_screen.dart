import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/firebase/providers.dart';
import '../auth/auth_controller.dart';
import 'profile_detail_screen.dart';

/// ✅ RENAMED to avoid your existing FutureProvider conflict
final userProfileStreamProvider = StreamProvider<Map<String, dynamic>?>((ref) {
  final user = ref.watch(firebaseAuthProvider).currentUser;
  if (user == null) return const Stream.empty();

  final db = ref.watch(firestoreProvider);
  return db.collection('users').doc(user.uid).snapshots().map((d) => d.data());
});

final profileSummaryProvider = FutureProvider<ProfileSummary>((ref) async {
  final user = ref.watch(firebaseAuthProvider).currentUser;
  if (user == null) return ProfileSummary.empty();

  final db = ref.watch(firestoreProvider);

  final snap = await db
      .collection('activities')
      .where('userId', isEqualTo: user.uid)
      .orderBy('startTime', descending: true)
      .limit(250)
      .get();

  final int totalActivities = snap.docs.length;
  double totalMeters = 0.0;
  int totalSeconds = 0;

  double longestMeters = 0.0;
  int? bestPaceSecPerKm;

  for (final doc in snap.docs) {
    final d = doc.data();

    final meters = (d['distanceMeters'] as num?)?.toDouble() ?? 0.0;
    final seconds = (d['durationSec'] as num?)?.toInt() ?? 0;
    final paceAny = d['avgPaceSecPerKm'];

    totalMeters += meters;
    totalSeconds += seconds;

    if (meters > longestMeters) longestMeters = meters;

    if (paceAny != null) {
      final p = (paceAny as num).toInt();
      if (p > 30 && p < 2000) {
        if (bestPaceSecPerKm == null || p < bestPaceSecPerKm!) {
          bestPaceSecPerKm = p;
        }
      }
    }
  }

  return ProfileSummary(
    totalActivities: totalActivities,
    totalMeters: totalMeters,
    totalSeconds: totalSeconds,
    longestMeters: longestMeters,
    bestPaceSecPerKm: bestPaceSecPerKm,
  );
});

final recentActivitiesProvider = FutureProvider<List<ActivityItem>>((
  ref,
) async {
  final user = ref.watch(firebaseAuthProvider).currentUser;
  if (user == null) return [];

  final db = ref.watch(firestoreProvider);

  final snap = await db
      .collection('activities')
      .where('userId', isEqualTo: user.uid)
      .orderBy('startTime', descending: true)
      .limit(10)
      .get();

  return snap.docs.map((doc) {
    final d = doc.data();
    final ts = (d['startTime'] as Timestamp?)?.toDate();

    return ActivityItem(
      id: doc.id,
      type: (d['type'] ?? 'run').toString(),
      startTime: ts,
      distanceMeters: (d['distanceMeters'] as num?)?.toDouble() ?? 0.0,
      durationSec: (d['durationSec'] as num?)?.toInt() ?? 0,
    );
  }).toList();
});

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  Future<void> _uploadAvatar(BuildContext context, WidgetRef ref) async {
    final user = ref.read(firebaseAuthProvider).currentUser;
    if (user == null) return;

    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 80,
        maxWidth: 900,
      );
      if (picked == null) return;

      final file = File(picked.path);

      final storageRef = FirebaseStorage.instance.ref(
        'avatars/${user.uid}.jpg',
      );

      await storageRef.putFile(file);
      final url = await storageRef.getDownloadURL();

      final db = ref.read(firestoreProvider);
      await db.collection('users').doc(user.uid).set({
        'avatarUrl': url,
      }, SetOptions(merge: true));

      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Avatar updated ✅')));
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Avatar upload failed: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(firebaseAuthProvider).currentUser;

    if (user == null) {
      return const Scaffold(body: Center(child: Text('Not logged in')));
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Profile'),
        actions: [
          IconButton(
            tooltip: 'Sign out',
            onPressed: () =>
                ref.read(authControllerProvider.notifier).signOut(),
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(profileSummaryProvider);
          ref.invalidate(recentActivitiesProvider);
          ref.invalidate(userProfileStreamProvider);
        },
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            /// ✅ HERO HEADER (Strava style)
            Consumer(
              builder: (context, ref, _) {
                final profAsync = ref.watch(userProfileStreamProvider);

                return profAsync.when(
                  loading: () => const _HeroLoading(),
                  error: (e, _) => _HeroError(text: e.toString()),
                  data: (profile) {
                    final firstName = (profile?['firstName'] ?? '').toString();
                    final lastName = (profile?['lastName'] ?? '').toString();
                    final fullName = ('$firstName $lastName').trim();

                    final avatarUrl = (profile?['avatarUrl'] ?? '').toString();
                    final followers =
                        (profile?['followers'] as num?)?.toInt() ?? 0;
                    final following =
                        (profile?['following'] as num?)?.toInt() ?? 0;

                    return _StravaHeroHeader(
                      name: fullName.isEmpty
                          ? (user.displayName?.trim().isNotEmpty == true
                                ? user.displayName!.trim()
                                : (user.email ?? 'TrackMate Athlete'))
                          : fullName,
                      email: user.email ?? '',
                      avatarUrl: avatarUrl.isEmpty ? null : avatarUrl,
                      followers: followers,
                      following: following,
                      onEditAvatar: () => _uploadAvatar(context, ref),
                      onOpenDetails: () async {
                        await Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const ProfileDetailScreen(),
                          ),
                        );
                        ref.invalidate(userProfileStreamProvider);
                      },
                    );
                  },
                );
              },
            ),

            const SizedBox(height: 14),

            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Consumer(
                builder: (context, ref, _) {
                  final summaryAsync = ref.watch(profileSummaryProvider);
                  return summaryAsync.when(
                    loading: () => const _LoadingCard(height: 120),
                    error: (e, _) => _ErrorCard(error: e.toString()),
                    data: (s) => _SummaryGrid(
                      totalActivities: s.totalActivities,
                      totalKm: s.totalKm,
                      totalHours: s.totalHours,
                    ),
                  );
                },
              ),
            ),

            const SizedBox(height: 14),

            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                'Recent Activities',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            const SizedBox(height: 8),

            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Consumer(
                builder: (context, ref, _) {
                  final recentAsync = ref.watch(recentActivitiesProvider);
                  return recentAsync.when(
                    loading: () => const _LoadingList(),
                    error: (e, _) => _ErrorCard(error: e.toString()),
                    data: (items) {
                      if (items.isEmpty) {
                        return const _EmptyCard(
                          text: 'No activities yet. Start tracking!',
                        );
                      }
                      return Column(
                        children: [
                          for (final a in items) ...[
                            _ActivityTile(activity: a),
                            const SizedBox(height: 10),
                          ],
                        ],
                      );
                    },
                  );
                },
              ),
            ),

            const SizedBox(height: 18),

            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: FilledButton.icon(
                onPressed: () =>
                    ref.read(authControllerProvider.notifier).signOut(),
                icon: const Icon(Icons.logout),
                label: const Text('Sign out'),
              ),
            ),

            const SizedBox(height: 28),
          ],
        ),
      ),
    );
  }
}

/// ----------------------
/// MODELS
/// ----------------------

class ProfileSummary {
  final int totalActivities;
  final double totalMeters;
  final int totalSeconds;
  final double longestMeters;
  final int? bestPaceSecPerKm;

  const ProfileSummary({
    required this.totalActivities,
    required this.totalMeters,
    required this.totalSeconds,
    required this.longestMeters,
    required this.bestPaceSecPerKm,
  });

  factory ProfileSummary.empty() => const ProfileSummary(
    totalActivities: 0,
    totalMeters: 0,
    totalSeconds: 0,
    longestMeters: 0,
    bestPaceSecPerKm: null,
  );

  double get totalKm => totalMeters / 1000.0;
  double get totalHours => totalSeconds / 3600.0;
}

class ActivityItem {
  final String id;
  final String type;
  final DateTime? startTime;
  final double distanceMeters;
  final int durationSec;

  const ActivityItem({
    required this.id,
    required this.type,
    required this.startTime,
    required this.distanceMeters,
    required this.durationSec,
  });

  double get km => distanceMeters / 1000.0;
}

/// ----------------------
/// HERO HEADER UI
/// ----------------------

class _StravaHeroHeader extends StatelessWidget {
  final String name;
  final String email;
  final String? avatarUrl;
  final int followers;
  final int following;
  final VoidCallback onEditAvatar;
  final VoidCallback onOpenDetails;

  const _StravaHeroHeader({
    required this.name,
    required this.email,
    required this.avatarUrl,
    required this.followers,
    required this.following,
    required this.onEditAvatar,
    required this.onOpenDetails,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onOpenDetails,
      child: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFFFF6A00), Color(0xFFFF3D00)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        padding: const EdgeInsets.fromLTRB(20, 42, 20, 26),
        child: Column(
          children: [
            Stack(
              children: [
                CircleAvatar(
                  radius: 52,
                  backgroundColor: Colors.white,
                  backgroundImage: (avatarUrl != null && avatarUrl!.isNotEmpty)
                      ? NetworkImage(avatarUrl!)
                      : null,
                  child: (avatarUrl == null || avatarUrl!.isEmpty)
                      ? const Icon(Icons.person, size: 52, color: Colors.orange)
                      : null,
                ),
                Positioned(
                  bottom: 0,
                  right: 0,
                  child: GestureDetector(
                    onTap: onEditAvatar,
                    child: const CircleAvatar(
                      radius: 16,
                      backgroundColor: Colors.black,
                      child: Icon(Icons.edit, size: 16, color: Colors.white),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              name,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 4),
            Text(email, style: const TextStyle(color: Colors.white70)),
            const SizedBox(height: 18),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _FollowCounter(label: 'Followers', value: followers),
                const SizedBox(width: 34),
                _FollowCounter(label: 'Following', value: following),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _FollowCounter extends StatelessWidget {
  final String label;
  final int value;
  const _FollowCounter({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          value.toString(),
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
        Text(label, style: const TextStyle(color: Colors.white70)),
      ],
    );
  }
}

class _HeroLoading extends StatelessWidget {
  const _HeroLoading();

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 220,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xFFFF6A00), Color(0xFFFF3D00)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: const Center(
        child: CircularProgressIndicator(color: Colors.white),
      ),
    );
  }
}

class _HeroError extends StatelessWidget {
  final String text;
  const _HeroError({required this.text});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 220,
      color: Colors.red.shade100,
      padding: const EdgeInsets.all(16),
      child: Center(child: Text(text)),
    );
  }
}

/// ----------------------
/// SUMMARY UI
/// ----------------------

class _SummaryGrid extends StatelessWidget {
  final int totalActivities;
  final double totalKm;
  final double totalHours;

  const _SummaryGrid({
    required this.totalActivities,
    required this.totalKm,
    required this.totalHours,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _StatCard(label: 'Activities', value: '$totalActivities'),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _StatCard(
            label: 'Distance',
            value: '${totalKm.toStringAsFixed(1)} km',
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _StatCard(
            label: 'Time',
            value: '${totalHours.toStringAsFixed(1)} h',
          ),
        ),
      ],
    );
  }
}

class _StatCard extends StatelessWidget {
  final String label;
  final String value;

  const _StatCard({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
        child: Column(
          children: [
            Text(value, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 2),
            Text(label, style: Theme.of(context).textTheme.labelMedium),
          ],
        ),
      ),
    );
  }
}

/// ----------------------
/// RECENT UI
/// ----------------------

class _ActivityTile extends StatelessWidget {
  final ActivityItem activity;
  const _ActivityTile({required this.activity});

  String _fmtTime(DateTime? dt) {
    if (dt == null) return '';
    return '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
  }

  String _fmtDuration(int sec) {
    final m = sec ~/ 60;
    final s = sec % 60;
    return '${m}m ${s}s';
  }

  IconData _iconForType(String t) {
    switch (t) {
      case 'walk':
        return Icons.directions_walk;
      case 'cycle':
        return Icons.directions_bike;
      default:
        return Icons.directions_run;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        leading: CircleAvatar(child: Icon(_iconForType(activity.type))),
        title: Text(
          '${activity.type.toUpperCase()} • ${activity.km.toStringAsFixed(2)} km',
        ),
        subtitle: Text(
          '${_fmtTime(activity.startTime)} • ${_fmtDuration(activity.durationSec)}',
        ),
      ),
    );
  }
}

class _LoadingCard extends StatelessWidget {
  final double height;
  const _LoadingCard({required this.height});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: SizedBox(
        height: height,
        child: const Center(child: CircularProgressIndicator()),
      ),
    );
  }
}

class _LoadingList extends StatelessWidget {
  const _LoadingList();

  @override
  Widget build(BuildContext context) {
    return const Column(
      children: [
        _LoadingCard(height: 80),
        SizedBox(height: 10),
        _LoadingCard(height: 80),
      ],
    );
  }
}

class _EmptyCard extends StatelessWidget {
  final String text;
  const _EmptyCard({required this.text});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Center(child: Text(text)),
      ),
    );
  }
}

class _ErrorCard extends StatelessWidget {
  final String error;
  const _ErrorCard({required this.error});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Text('Error: $error'),
      ),
    );
  }
}
