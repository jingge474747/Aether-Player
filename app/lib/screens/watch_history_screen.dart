import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/media_models.dart';
import '../providers/auth_provider.dart';
import '../providers/home_provider.dart';
import '../providers/player_provider.dart';
import '../services/api_client.dart';
import '../theme/app_breakpoints.dart';
import '../theme/app_colors.dart';
import '../utils/media_navigation.dart';

/// 完整「历史观看」页面 — 展示近期观看过的影片与剧集，支持一键续播、跳转详情与清理本地记录。
class WatchHistoryPage extends ConsumerWidget {
  final VoidCallback? onBack;

  const WatchHistoryPage({super.key, this.onBack});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final homeState = ref.watch(homeProvider);
    final auth = ref.watch(authProvider).authResult;
    final serverUrl = (auth?.serverUrl.isNotEmpty == true)
        ? auth!.serverUrl
        : ApiClient.activeServerUrl;
    final token = auth?.token;
    final pad = AetherBreakpoints.pagePadding(context);
    final canGoBack = onBack != null || Navigator.of(context).canPop();
    final items = homeState.watchHistory;

    return Scaffold(
      backgroundColor: AppColors.deepVoid,
      body: SafeArea(
        child: Column(
          children: [
            // ── 顶部栏 ──
            Padding(
              padding: EdgeInsets.fromLTRB(pad, 14, pad, 12),
              child: Row(
                children: [
                  if (canGoBack) ...[
                    GestureDetector(
                      onTap: () {
                        if (onBack != null) {
                          onBack!();
                        } else {
                          Navigator.of(context).maybePop();
                        }
                      },
                      child: Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: AppColors.nebulaDark,
                          borderRadius: BorderRadius.circular(AppColors.radiusSm),
                          border: Border.all(color: AppColors.borderSubtle),
                        ),
                        child: const Icon(
                          Icons.arrow_back_rounded,
                          color: AppColors.textSecondary,
                          size: 18,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                  ],
                  const Icon(
                    Icons.history_rounded,
                    color: AppColors.loneOrange,
                    size: 22,
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      '历史观看',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: '刷新历史记录',
                    icon: const Icon(
                      Icons.refresh_rounded,
                      size: 20,
                      color: AppColors.textSecondary,
                    ),
                    onPressed: () =>
                        ref.read(homeProvider.notifier).refreshWatchHistory(),
                  ),
                  if (items.isNotEmpty)
                    TextButton.icon(
                      onPressed: () => _confirmClear(context, ref),
                      icon: const Icon(
                        Icons.delete_sweep_outlined,
                        size: 18,
                        color: AppColors.textSecondary,
                      ),
                      label: const Text(
                        '清空本地记录',
                        style: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 12,
                        ),
                      ),
                    ),
                ],
              ),
            ),

            // ── 列表内容 ──
            Expanded(
              child: items.isEmpty
                  ? _buildEmptyState(context, ref)
                  : ListView.separated(
                      padding: EdgeInsets.fromLTRB(pad, 8, pad, 32),
                      itemCount: items.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (context, index) {
                        final item = items[index];
                        return _WatchHistoryTile(
                          item: item,
                          serverUrl: serverUrl,
                          token: token,
                          onPlay: () async {
                            await playOrOpenMediaItem(context, item);
                            if (context.mounted) {
                              unawaited(
                                ref
                                    .read(homeProvider.notifier)
                                    .refreshWatchHistory(),
                              );
                            }
                          },
                          onDetail: () async {
                            await openMediaItem(context, item);
                            if (context.mounted) {
                              unawaited(
                                ref
                                    .read(homeProvider.notifier)
                                    .refreshWatchHistory(),
                              );
                            }
                          },
                          onRemove: () => ref
                              .read(homeProvider.notifier)
                              .removeWatchHistoryItem(item.id),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context, WidgetRef ref) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.history_toggle_off_rounded,
              size: 48,
              color: AppColors.textTertiary,
            ),
            const SizedBox(height: 14),
            const Text(
              '暂无历史观看记录',
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              '播放过的影片与剧集会自动记录在这里，支持一键续播',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AppColors.textTertiary,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 16),
            TextButton.icon(
              onPressed: () =>
                  ref.read(homeProvider.notifier).refreshWatchHistory(),
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('同步服务器记录'),
              style: TextButton.styleFrom(
                foregroundColor: AppColors.celestialCyan,
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _confirmClear(BuildContext context, WidgetRef ref) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('清空本地观看记录'),
        content: const Text(
          '确定清空本机保存的观看历史吗？（Emby 服务器端已同步的观看进度不会被删除）',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () async {
              Navigator.pop(ctx);
              await ref.read(homeProvider.notifier).clearLocalWatchHistory();
            },
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            child: const Text('清空'),
          ),
        ],
      ),
    );
  }
}

class _WatchHistoryTile extends StatefulWidget {
  final MediaItem item;
  final String serverUrl;
  final String? token;
  final VoidCallback onPlay;
  final VoidCallback onDetail;
  final VoidCallback onRemove;

  const _WatchHistoryTile({
    required this.item,
    required this.serverUrl,
    this.token,
    required this.onPlay,
    required this.onDetail,
    required this.onRemove,
  });

  @override
  State<_WatchHistoryTile> createState() => _WatchHistoryTileState();
}

class _WatchHistoryTileState extends State<_WatchHistoryTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final ud = item.userData;
    final progress = item.effectiveProgress;
    final thumbUrl = ApiClient.heroImageUrl(
      item,
      serverUrl: widget.serverUrl,
      token: widget.token,
      maxWidth: 420,
    );
    final statusText = formatWatchStatus(item);
    final timeAgo = formatRelativePlayedTime(ud?.lastPlayedDate);

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: widget.onPlay,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: _hovered ? AppColors.lonePanelElevated : AppColors.lonePanel,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: _hovered
                  ? AppColors.loneOrange.withValues(alpha: 0.5)
                  : AppColors.loneHairline,
            ),
          ),
          child: Row(
            children: [
              // ── 16:9 缩略图 + 进度条 ──
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: SizedBox(
                  width: 148,
                  height: 84,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Container(
                        color: AppColors.stardust,
                        child: thumbUrl.isNotEmpty
                            ? Image.network(
                                thumbUrl,
                                fit: BoxFit.cover,
                                headers: ApiClient.sanitizeImageHeaders(),
                                errorBuilder: (_, __, ___) => const Icon(
                                  Icons.movie_outlined,
                                  color: AppColors.textTertiary,
                                  size: 28,
                                ),
                              )
                            : const Icon(
                                Icons.movie_outlined,
                                color: AppColors.textTertiary,
                                size: 28,
                              ),
                      ),
                      DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Colors.transparent,
                              Colors.black.withValues(alpha: 0.65),
                            ],
                          ),
                        ),
                      ),
                      Center(
                        child: Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: Colors.black.withValues(alpha: 0.55),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.28),
                            ),
                          ),
                          child: const Icon(
                            Icons.play_arrow_rounded,
                            color: Colors.white,
                            size: 20,
                          ),
                        ),
                      ),
                      if (progress > 0 || (ud?.played ?? false))
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: 0,
                          child: LinearProgressIndicator(
                            value: (ud?.played ?? false) ? 1.0 : progress,
                            minHeight: 3,
                            backgroundColor: Colors.white24,
                            valueColor: AlwaysStoppedAnimation<Color>(
                              (ud?.played ?? false)
                                  ? AppColors.auroraGreen
                                  : AppColors.loneOrange,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 14),

              // ── 文字信息 ──
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.displayTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    if (item.isEpisode &&
                        item.name.isNotEmpty &&
                        item.name != item.displayTitle)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Text(
                          item.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (statusText.isNotEmpty)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: (ud?.played ?? false)
                                  ? AppColors.auroraGreen.withValues(alpha: 0.14)
                                  : AppColors.loneOrange.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              statusText,
                              style: TextStyle(
                                color: (ud?.played ?? false)
                                    ? AppColors.auroraGreen
                                    : AppColors.loneOrange,
                                fontSize: 11,
                                fontFamily: 'DM Mono',
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        if (timeAgo.isNotEmpty)
                          Text(
                            timeAgo,
                            style: const TextStyle(
                              color: AppColors.textTertiary,
                              fontSize: 11,
                              fontFamily: 'DM Mono',
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),

              // ── 快捷操作（详情 / 移除） ──
              IconButton(
                tooltip: '查看详情',
                icon: const Icon(
                  Icons.info_outline_rounded,
                  size: 19,
                  color: AppColors.textSecondary,
                ),
                onPressed: widget.onDetail,
              ),
              IconButton(
                tooltip: '从本地历史移除',
                icon: const Icon(
                  Icons.close_rounded,
                  size: 18,
                  color: AppColors.textTertiary,
                ),
                onPressed: widget.onRemove,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 格式化单条历史的观看进度标签（例如 `看到 12:34` / `已看完` / `刚刚播放`）。
String formatWatchStatus(MediaItem item) {
  final ud = item.userData;
  if (ud == null) return '';
  if (ud.played) return '已看完';
  if (ud.playbackPositionTicks > 0) {
    final pos = Duration(microseconds: ud.playbackPositionTicks ~/ 10);
    return '看到 ${PlayerController.formatDuration(pos)}';
  }
  if (ud.progressPercent > 0) {
    return '看到 ${(ud.progressPercent * 100).round()}%';
  }
  return '近期观看';
}

/// 格式化相对观看时间（例如 `刚刚` / `5 分钟前` / `2 小时前` / `昨天` / `12-16`）。
String formatRelativePlayedTime(DateTime? dt) {
  if (dt == null || dt.millisecondsSinceEpoch <= 0) return '';
  final local = dt.toLocal();
  final diff = DateTime.now().difference(local);
  if (diff.inSeconds < 60) return '刚刚';
  if (diff.inMinutes < 60) return '${diff.inMinutes} 分钟前';
  if (diff.inHours < 24) return '${diff.inHours} 小时前';
  if (diff.inDays == 1) return '昨天';
  if (diff.inDays < 7) return '${diff.inDays} 天前';
  final m = local.month.toString().padLeft(2, '0');
  final d = local.day.toString().padLeft(2, '0');
  return '$m-$d';
}
