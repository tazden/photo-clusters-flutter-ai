import 'package:flutter/material.dart';
import 'package:photo_manager/photo_manager.dart';

import '../models/cluster.dart';
import '../models/mode.dart';
import '../services/clustering.dart';
import '../services/labeling_service.dart';
import '../services/photo_service.dart';
import '../widgets/cluster_card.dart';
import 'cluster_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  PermissionState? _permission;
  List<AssetEntity> _assets = [];
  List<PhotoCluster> _clusters = [];
  bool _loading = true;
  String? _error;

  ClusteringMode _mode = ClusteringMode.ai;

  int _progressDone = 0;
  int _progressTotal = 0;

  ImageLabelingService? _labeling;

  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  @override
  void dispose() {
    _labeling?.dispose();
    super.dispose();
  }

  Future<void> _bootstrap() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    final perm = await PhotoService.requestPermission();
    _permission = perm;

    if (!mounted) return;

    if (!perm.isAuth) {
      setState(() {
        _loading = false;
      });
      return;
    }

    try {
      final assets = await PhotoService.fetchRecentImages(maxAssets: 600);
      _assets = assets;
      await _recluster();
    } catch (e) {
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _recluster() async {
    setState(() {
      _loading = true;
      _progressDone = 0;
      _progressTotal = 0;
    });

    try {
      if (_mode == ClusteringMode.time) {
        final clusters = ClusteringService.clusterByTime(
          _assets,
          config: const TimeClusteringConfig(sessionGap: Duration(hours: 3), minClusterSize: 3),
        );
        setState(() {
          _clusters = clusters;
          _loading = false;
        });
      } else {
        _labeling ??= ImageLabelingService(confidenceThreshold: 0.55);

        final clusters = await ClusteringService.clusterByAi(
          _assets,
          _labeling!,
          config: const AiClusteringConfig(sessionGap: Duration(hours: 3), minGroupSize: 2),
          onProgress: (done, total) {
            if (!mounted) return;
            setState(() {
              _progressDone = done;
              _progressTotal = total;
            });
          },
        );

        setState(() {
          _clusters = clusters;
          _loading = false;
        });
      }
    } catch (e) {
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final perm = _permission;
    final canShowList = perm != null && perm.isAuth;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Photo Clusters'),
        actions: [
          PopupMenuButton<ClusteringMode>(
            initialValue: _mode,
            onSelected: (m) async {
              setState(() => _mode = m);
              await _recluster();
            },
            itemBuilder: (ctx) => const [
              PopupMenuItem(
                value: ClusteringMode.ai,
                child: Text('AI (ML Kit labels)'),
              ),
              PopupMenuItem(
                value: ClusteringMode.time,
                child: Text('Time (sessions)'),
              ),
            ],
            icon: const Icon(Icons.tune),
          ),
          IconButton(
            onPressed: _bootstrap,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: !canShowList
          ? _PermissionView(
              permission: perm,
              onOpenSettings: PhotoService.openSettings,
              onRetry: _bootstrap,
            )
          : _loading
              ? _LoadingView(done: _progressDone, total: _progressTotal)
              : _error != null
                  ? _ErrorView(message: _error!, onRetry: _bootstrap)
                  : _clusters.isEmpty
                      ? const Center(child: Text('Нет фото для отображения'))
                      : ListView.separated(
                          itemCount: _clusters.length,
                          separatorBuilder: (_, __) => const Divider(height: 1),
                          itemBuilder: (context, index) {
                            final c = _clusters[index];
                            return ClusterCard(
                              cluster: c,
                              onTap: () {
                                Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => ClusterScreen(cluster: c),
                                  ),
                                );
                              },
                            );
                          },
                        ),
    );
  }
}

class _LoadingView extends StatelessWidget {
  const _LoadingView({required this.done, required this.total});

  final int done;
  final int total;

  @override
  Widget build(BuildContext context) {
    final hasProgress = total > 0;
    final value = hasProgress ? (done / total).clamp(0.0, 1.0) : null;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 16),
            Text(hasProgress ? 'AI анализ: $done / $total' : 'Загрузка…'),
            if (hasProgress) ...[
              const SizedBox(height: 12),
              LinearProgressIndicator(value: value),
            ],
          ],
        ),
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Ошибка: $message', textAlign: TextAlign.center),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('Повторить'),
            ),
          ],
        ),
      ),
    );
  }
}

class _PermissionView extends StatelessWidget {
  const _PermissionView({
    required this.permission,
    required this.onOpenSettings,
    required this.onRetry,
  });

  final PermissionState? permission;
  final Future<void> Function() onOpenSettings;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    final p = permission;

    String text = 'Нужно разрешение на доступ к фото.';
    if (p == null) {
      text = 'Запрашиваем разрешение…';
    } else if (p.isLimited) {
      text = 'Доступ ограничен: выбраны не все фото. Можно открыть настройки и выбрать “Все фото”.';
    } else if (!p.isAuth) {
      text = 'Доступ к фото запрещён. Открой настройки и выдай разрешение.';
    }

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(text, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              alignment: WrapAlignment.center,
              children: [
                ElevatedButton.icon(
                  onPressed: () => onRetry(),
                  icon: const Icon(Icons.refresh),
                  label: const Text('Повторить'),
                ),
                OutlinedButton.icon(
                  onPressed: () => onOpenSettings(),
                  icon: const Icon(Icons.settings),
                  label: const Text('Настройки'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
