import 'package:flutter/material.dart';

import '../models/media_models.dart';
import '../screens/episode_detail_screen.dart';
import '../screens/media_detail_screen.dart';
import '../screens/phone_library_screen.dart';
import '../screens/player_page.dart';
import '../screens/series_detail_screen.dart';
import '../widgets/aether_page_route.dart';

/// 按条目类型选出对应的详情页。
///
/// 「判断类型 → 选详情页」这段逻辑此前在 home_tab（3 处）、
/// phone_library_screen、tv_home_screen 各写了一遍：
/// 新增一种详情页时要同步五处，漏一处就是点了没反应或跳错页。
Widget detailPageFor(MediaItem item) {
  if (item.isSeries) return SeriesDetailScreen(series: item);
  if (item.isEpisode) return EpisodeDetailScreen(item: item);
  if (item.type == 'BoxSet' ||
      item.type == 'Folder' ||
      item.type == 'CollectionFolder' ||
      item.type == 'MusicAlbum') {
    return LibraryContentPage(
      lib: MediaFolder(
        id: item.id,
        name: item.name,
        collectionType: item.type == 'MusicAlbum' ? 'music' : 'mixed',
      ),
    );
  }
  return MediaDetailScreen(item: item);
}

/// 打开条目对应的详情页（统一的右滑转场）。
///
/// 需要在 pop 之后再跳转的场景（例如搜索结果先关掉弹窗）不能用本函数：
/// 那时 context 已失效，应自行捕获 NavigatorState 并配合 [detailPageFor]。
Future<void> openMediaItem(BuildContext context, MediaItem item) {
  return Navigator.of(context).push(
    AetherPageRoute(
      page: detailPageFor(item),
      type: AetherTransitionType.slideFromRight,
    ),
  );
}

/// 直接启动条目播放（用于首页 Hero / 详情页主播放按钮）：
/// - 电影 / 单集 / 视频直接进入全屏 [PlayerPage]（自动携带续播进度与剧集上下文）
/// - 剧集总览等容器类型进入对应详情页
Future<void> playOrOpenMediaItem(BuildContext context, MediaItem item) {
  if (item.isSeries ||
      item.type == 'BoxSet' ||
      item.type == 'Folder' ||
      item.type == 'CollectionFolder' ||
      item.type == 'MusicAlbum') {
    return openMediaItem(context, item);
  }
  final ud = item.userData;
  final startAtMs = (ud != null && ud.playbackPositionTicks > 0 && !ud.played)
      ? ud.playbackPositionTicks ~/ 10000
      : 0;
  return Navigator.of(context, rootNavigator: true).push(
    MaterialPageRoute(
      builder: (_) => PlayerPage(
        itemId: item.id,
        title: item.displayTitle,
        startAtMs: startAtMs,
        seriesId: item.seriesId.isNotEmpty ? item.seriesId : null,
        seasonId: item.seasonId.isNotEmpty ? item.seasonId : null,
        item: item,
      ),
    ),
  );
}
