import 'package:photo_manager/photo_manager.dart';

class PhotoService {
  /// Fetch recent images from the "All/Recent" album.
  ///
  /// [maxAssets] is a safety cap to keep AI processing responsive.
  static Future<List<AssetEntity>> fetchRecentImages({
    int maxAssets = 600,
    int pageSize = 200,
  }) async {
    final paths = await PhotoManager.getAssetPathList(
      type: RequestType.image,
      onlyAll: true,
    );
    if (paths.isEmpty) return [];

    final all = paths.first;
    final total = await all.assetCountAsync;
    final cap = total < maxAssets ? total : maxAssets;

    final assets = <AssetEntity>[];
    var page = 0;
    while (assets.length < cap) {
      final pageAssets = await all.getAssetListPaged(
        page: page,
        size: pageSize,
      );
      if (pageAssets.isEmpty) break;
      assets.addAll(pageAssets);

      if (assets.length >= cap) break;
      page += 1;
    }

    // Sort newest -> oldest
    assets.sort((a, b) => b.createDateTime.compareTo(a.createDateTime));
    return assets.take(cap).toList();
  }

  static Future<PermissionState> requestPermission() async {
    return PhotoManager.requestPermissionExtend();
  }

  static Future<void> openSettings() => PhotoManager.openSetting();
}
