import 'dart:math';

import 'package:intl/intl.dart';
import 'package:photo_manager/photo_manager.dart';

import '../models/cluster.dart';
import 'labeling_service.dart';

class TimeClusteringConfig {
  const TimeClusteringConfig({
    this.sessionGap = const Duration(hours: 3),
    this.minClusterSize = 3,
  });

  final Duration sessionGap;
  final int minClusterSize;
}

class AiClusteringConfig {
  const AiClusteringConfig({
    this.sessionGap = const Duration(hours: 3),
    this.minGroupSize = 2,
    this.otherTitle = 'Разное',
  });

  final Duration sessionGap;
  final int minGroupSize;
  final String otherTitle;
}

class ClusteringService {
  static List<PhotoCluster> clusterByTime(
    List<AssetEntity> assets, {
    TimeClusteringConfig config = const TimeClusteringConfig(),
  }) {
    if (assets.isEmpty) return [];

    final sorted = List<AssetEntity>.from(assets)
      ..sort((a, b) => b.createDateTime.compareTo(a.createDateTime));

    final clusters = <List<AssetEntity>>[];
    var current = <AssetEntity>[sorted.first];

    for (var i = 1; i < sorted.length; i++) {
      final prev = sorted[i - 1];
      final next = sorted[i];
      final gap = prev.createDateTime.difference(next.createDateTime).abs();
      if (gap <= config.sessionGap) {
        current.add(next);
      } else {
        clusters.add(current);
        current = <AssetEntity>[next];
      }
    }
    clusters.add(current);

    // Merge small clusters into previous if same day
    final merged = <List<AssetEntity>>[];
    for (final c in clusters) {
      if (merged.isEmpty) {
        merged.add(c);
        continue;
      }
      if (c.length < config.minClusterSize) {
        final prev = merged.last;
        final sameDay = _isSameDay(prev.last.createDateTime, c.first.createDateTime);
        if (sameDay) {
          prev.addAll(c);
          continue;
        }
      }
      merged.add(c);
    }

    return merged.map((list) => _toCluster(list, title: _timeTitle(list))).toList();
  }

  /// AI clustering:
  /// 1) build time sessions
  /// 2) inside each session split by best ML Kit label
  static Future<List<PhotoCluster>> clusterByAi(
    List<AssetEntity> assets,
    ImageLabelingService labeling, {
    AiClusteringConfig config = const AiClusteringConfig(),
    void Function(int done, int total)? onProgress,
  }) async {
    if (assets.isEmpty) return [];

    final sessions = _timeSessions(assets, gap: config.sessionGap);

    final result = <PhotoCluster>[];
    final total = sessions.fold<int>(0, (s, e) => s + e.length);
    var done = 0;

    for (final session in sessions) {
      final groups = <String, List<AssetEntity>>{};
      final other = <AssetEntity>[];

      for (final asset in session) {
        final label = await labeling.bestLabelName(asset);
        done += 1;
        onProgress?.call(done, max(done, total));

        if (label == null || label.trim().isEmpty) {
          other.add(asset);
          continue;
        }
        groups.putIfAbsent(label, () => []).add(asset);
      }

      // Move small groups into "Other"
      final finalGroups = <String, List<AssetEntity>>{};
      for (final entry in groups.entries) {
        if (entry.value.length < config.minGroupSize) {
          other.addAll(entry.value);
        } else {
          finalGroups[entry.key] = entry.value;
        }
      }
      if (other.isNotEmpty) {
        finalGroups[config.otherTitle] = other;
      }

      final sessionTitlePrefix = _sessionTimeRange(session);
      for (final entry in finalGroups.entries) {
        entry.value.sort((a, b) => b.createDateTime.compareTo(a.createDateTime));
        final title = '${entry.key} · $sessionTitlePrefix';
        result.add(_toCluster(entry.value, title: title));
      }
    }

    result.sort((a, b) => b.start.compareTo(a.start));
    return result;
  }

  // --- helpers ---
  static List<List<AssetEntity>> _timeSessions(
    List<AssetEntity> assets, {
    required Duration gap,
  }) {
    final sorted = List<AssetEntity>.from(assets)
      ..sort((a, b) => b.createDateTime.compareTo(a.createDateTime));

    final sessions = <List<AssetEntity>>[];
    var current = <AssetEntity>[sorted.first];

    for (var i = 1; i < sorted.length; i++) {
      final prev = sorted[i - 1];
      final next = sorted[i];
      final diff = prev.createDateTime.difference(next.createDateTime).abs();
      if (diff <= gap) {
        current.add(next);
      } else {
        sessions.add(current);
        current = <AssetEntity>[next];
      }
    }
    sessions.add(current);
    return sessions;
  }

  static PhotoCluster _toCluster(List<AssetEntity> assets, {required String title}) {
    final start = assets.first.createDateTime;
    final end = assets.last.createDateTime;
    return PhotoCluster(
      id: '${start.millisecondsSinceEpoch}_${assets.length}_$title',
      title: title,
      start: start,
      end: end,
      assets: assets,
    );
  }

  static String _timeTitle(List<AssetEntity> assets) {
    final dfDate = DateFormat('d MMM yyyy');
    final dfTime = DateFormat('HH:mm');
    final start = assets.first.createDateTime;
    final end = assets.last.createDateTime;

    final date = dfDate.format(start);
    final timeRange = '${dfTime.format(end)}–${dfTime.format(start)}';
    return '$date · $timeRange';
  }

  static String _sessionTimeRange(List<AssetEntity> session) {
    final dfTime = DateFormat('HH:mm');
    final start = session.first.createDateTime;
    final end = session.last.createDateTime;
    return '${dfTime.format(end)}–${dfTime.format(start)}';
  }

  static bool _isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;
}
