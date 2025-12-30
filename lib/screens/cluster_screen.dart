import 'package:flutter/material.dart';

import '../models/cluster.dart';
import '../widgets/asset_tile.dart';

class ClusterScreen extends StatelessWidget {
  const ClusterScreen({super.key, required this.cluster});

  final PhotoCluster cluster;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(cluster.title),
      ),
      body: GridView.builder(
        padding: const EdgeInsets.all(12),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 3,
          crossAxisSpacing: 8,
          mainAxisSpacing: 8,
        ),
        itemCount: cluster.assets.length,
        itemBuilder: (context, index) {
          final asset = cluster.assets[index];
          return AssetTile(asset: asset);
        },
      ),
    );
  }
}
