import 'package:photo_manager/photo_manager.dart';

class PhotoCluster {
  PhotoCluster({
    required this.id,
    required this.title,
    required this.start,
    required this.end,
    required this.assets,
  });

  final String id;
  final String title;
  final DateTime start;
  final DateTime end;
  final List<AssetEntity> assets;

  AssetEntity get cover => assets.first;
  int get count => assets.length;
}
