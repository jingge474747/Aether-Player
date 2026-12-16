import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../i18n/strings.g.dart';
import '../providers/auth_provider.dart';
import '../providers/home_provider.dart';
import '../services/api_client.dart';
import '../models/media_models.dart';
import '../theme/app_colors.dart';
import '../theme/app_breakpoints.dart';
import '../utils/media_navigation.dart';
import '../widgets/aether_card.dart';
import '../widgets/aether_button.dart';
import '../widgets/aether_hero.dart';
import '../widgets/orbital_chrome.dart';
import '../widgets/media_card.dart';
import '../widgets/scroll_arrows.dart';
import '../widgets/aether_page_route.dart';
import 'phone_library_screen.dart';
import 'server_selection_screen.dart';
import 'watch_history_screen.dart';

class HomeTab extends ConsumerStatefulWidget {
  const HomeTab({super.key});

  @override
  ConsumerState<HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends ConsumerState<HomeTab> {
  String? _serverUrl;
  final PageController _heroController = PageController(viewportFraction: 0.92);
  int _currentPage = 0;
  String? _selectedCategory; // null = 全部, 'movies', 'tvshows', 'music'

  void _showSearchOverlay(BuildContext context) {
    showSearchDialog(context);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadServerUrl();
      ref.read(homeProvider.notifier).loadAll();
    });
  }

  Future<void> _loadServerUrl() async {
    final url = await ref.read(storageServiceProvider).getServerUrl();
    if (mounted) setState(() => _serverUrl = url);
  }

  Future<void> _openItemAndRefresh(BuildContext context, MediaItem item) async {
    await openMediaItem(context, item);
    if (mounted) {
      unawaited(ref.read(homeProvider.notifier).loadAll());
    }
  }

  Future<void> _playItemAndRefresh(BuildContext context, MediaItem item) async {
    await playOrOpenMediaItem(context, item);
    if (mounted) {
      unawaited(ref.read(homeProvider.notifier).loadAll());
    }
  }

  void _openLibrary(
    BuildContext context,
    MediaFolder lib,
    String serverUrl,
    String? token,
  ) {
    Navigator.of(context).push(
      AetherPageRoute(
        page: LibraryContentPage(
          lib: lib,
          serverUrl: serverUrl,
          token: token,
        ),
        type: AetherTransitionType.slideFromRight,
      ),
    );
  }

  @override
  void dispose() {
    _heroController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Translations.of(context);
    final authState = ref.watch(authProvider);
    final homeState = ref.watch(homeProvider);
    final userName = authState.authResult?.user.name ?? '';
    final token = authState.authResult?.token;
    final activeServerUrl =
        (authState.authResult?.serverUrl.isNotEmpty == true)
            ? authState.authResult!.serverUrl
            : (_serverUrl ?? ApiClient.activeServerUrl);
    final pad = AetherBreakpoints.pagePadding(context);

    final isCompact = MediaQuery.sizeOf(context).width < 720;

    return Stack(
      children: [
        // ── 深空同心星轨与 `+` 十字校准刻度背景 ──
        const Positioned.fill(child: OrbitalGridBackground()),
        // ── 主内容 ──
        CustomScrollView(
          slivers: [
            // ── 移动端保留顶部 App Bar；桌面端左侧已有 AETHER / TERMINAL 铭牌，不再重复 ──
            if (isCompact)
              SliverAppBar(
                floating: true,
                backgroundColor: AppColors.lonePanel,
                surfaceTintColor: Colors.transparent,
                title: Row(
                  children: const [
                    OrbitalRingLogo(size: 30),
                    SizedBox(width: 8),
                    Text(
                      'AETHER',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 2.4,
                        color: AppColors.loneIvory,
                      ),
                    ),
                  ],
                ),
                actions: [
                  IconButton(
                    icon: const Icon(Icons.search_rounded, color: AppColors.textSecondary),
                    onPressed: () => _showSearchOverlay(context),
                  ),
                  IconButton(
                    icon: const Icon(Icons.refresh_rounded, color: AppColors.textSecondary),
                    onPressed: () => ref.read(homeProvider.notifier).loadAll(),
                  ),
                ],
                bottom: const PreferredSize(
                  preferredSize: Size.fromHeight(2),
                  child: OrbitalSpectrumBar(height: 2),
                ),
              )
            else
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(pad, 18, pad, 12),
                  child: Row(
                    children: [
                      Text(
                        t.home.welcome(name: userName),
                        style: const TextStyle(
                          fontSize: 13,
                          fontFamily: 'DM Mono',
                          letterSpacing: 1.0,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      const Spacer(),
                      IconButton(
                        icon: const Icon(
                          Icons.refresh_rounded,
                          size: 18,
                          color: AppColors.textSecondary,
                        ),
                        tooltip: '刷新媒体库',
                        onPressed: () => ref.read(homeProvider.notifier).loadAll(),
                      ),
                    ],
                  ),
                ),
              ),

            // ── 移动端 Welcome ──
            if (isCompact)
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(pad, 12, pad, 16),
                  child: Text(
                    t.home.welcome(name: userName),
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      color: AppColors.loneIvory,
                      letterSpacing: -0.3,
                    ),
                  ),
                ),
              ),

            // ── Loading ──
            if (homeState.isLoading && homeState.resumeItems.isEmpty)
              const SliverToBoxAdapter(
                child: SizedBox(
                  height: 200,
                  child: Center(
                    child: CircularProgressIndicator(
                      color: AppColors.loneOrange,
                      strokeWidth: 2,
                    ),
                  ),
                ),
              ),

            // ── Hero Banner (Resume 首项) ──
            if (homeState.resumeItems.isNotEmpty)
              SliverToBoxAdapter(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      height: AetherBreakpoints.heroHeight(context),
                      child: PageView.builder(
                        controller: _heroController,
                        itemCount: homeState.resumeItems.length.clamp(0, 5),
                        onPageChanged: (index) => setState(() => _currentPage = index),
                        itemBuilder: (context, index) {
                          final item = homeState.resumeItems[index];
                          final imageUrl = ApiClient.heroImageUrl(
                            item,
                            serverUrl: activeServerUrl,
                            token: token,
                            maxWidth: 960,
                          );
                          return Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            child: AetherHero.carousel(
                              imageUrl: imageUrl,
                              headers: ApiClient.sanitizeImageHeaders(),
                              title: item.isEpisode && item.seriesName.isNotEmpty
                                  ? item.seriesName
                                  : item.name,
                              subtitle: item.isEpisode
                                  ? [
                                      if (item.episodeLabel.isNotEmpty)
                                        item.episodeLabel,
                                      if (item.overview.isNotEmpty)
                                        item.overview
                                      else if (item.name.isNotEmpty)
                                        item.name,
                                    ].join(' · ')
                                  : item.overview,
                              tags: [
                                if (item.isEpisode) 'SERIES',
                                if (item.isMovie) 'MOVIE',
                                if (item.productionYear > 0) '${item.productionYear}',
                                'DIRECT PLAY',
                              ],
                              rating: item.communityRating,
                              primaryAction: OrbitalChamferButton(
                                label: 'PLAY',
                                icon: Icons.play_arrow_rounded,
                                filled: true,
                                onPressed: () => _playItemAndRefresh(context, item),
                              ),
                              secondaryAction: OrbitalChamferButton(
                                label: 'INFO',
                                filled: false,
                                onPressed: () => _openItemAndRefresh(context, item),
                              ),
                              onTap: () => _openItemAndRefresh(context, item),
                            ),
                          );
                        },
                      ),
                    ),
                    // ── Carousel dot indicators ──
                    if (homeState.resumeItems.length > 1)
                      Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: List.generate(
                            homeState.resumeItems.length.clamp(0, 5),
                            (index) => AnimatedContainer(
                              duration: const Duration(milliseconds: 300),
                              margin: const EdgeInsets.symmetric(horizontal: 3),
                              width: _currentPage == index ? 20 : 6,
                              height: 4,
                              decoration: BoxDecoration(
                                color: _currentPage == index
                                    ? AppColors.loneOrange
                                    : AppColors.textTertiary.withValues(alpha: 0.4),
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),

            // ── Error ──
            if (homeState.error != null)
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: pad, vertical: 12),
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppColors.error.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: AppColors.error.withValues(alpha: 0.2),
                        width: 0.5,
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.error_outline, color: AppColors.error, size: 20),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            homeState.error!,
                            style: const TextStyle(
                              color: AppColors.error,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

            // ── 历史观看（支持一键快速跳转续播 + 查看全部） ──
            SliverToBoxAdapter(
              child: _WatchHistoryRow(
                items: homeState.watchHistory,
                serverUrl: activeServerUrl,
                token: token,
                onPlayTap: (item) => _playItemAndRefresh(context, item),
                onDetailTap: (item) => _openItemAndRefresh(context, item),
                onSeeAll: () {
                  Navigator.of(context).push(
                    AetherPageRoute(
                      page: const WatchHistoryPage(),
                      type: AetherTransitionType.slideFromRight,
                    ),
                  );
                },
              ),
            ),

            // ── Continue Watching ──
            if (homeState.resumeItems.isNotEmpty)
              SliverToBoxAdapter(
                child: _SectionRow(
                  title: t.home.continueWatching,
                  items: homeState.resumeItems,
                  serverUrl: activeServerUrl,
                  token: token,
                  titleIcon: Icons.play_circle_outline,
                  onItemTap: (item) => _openItemAndRefresh(context, item),
                ),
              ),

            // ── Library Shortcuts ──
            if (homeState.libraries.isNotEmpty)
              SliverToBoxAdapter(
                child: _LibraryRow(
                  libraries: homeState.libraries,
                  libraryItems: homeState.libraryItems,
                  libraryCounts: homeState.libraryCounts,
                  serverUrl: activeServerUrl,
                  token: token,
                  onLibraryTap: (lib) =>
                      _openLibrary(context, lib, activeServerUrl, token),
                ),
              ),
            // ── 分类筛选标签 ──
            if (homeState.libraries.isNotEmpty)
              SliverToBoxAdapter(
                child: _CategoryFilterBar(
                  libraries: homeState.libraries,
                  onFilterChanged: (type) {
                    setState(() => _selectedCategory = type);
                  },
                ),
              ),

            // ── Per-library rows ──
            for (final lib in homeState.libraries.where((lib) {
              if (_selectedCategory == null) return true;
              return lib.collectionType == _selectedCategory;
            })) ...[
              if (homeState.libraryItems.containsKey(lib.id) &&
                  homeState.libraryItems[lib.id]!.isNotEmpty)
                SliverToBoxAdapter(
                  child: _SectionRow(
                    title: lib.name,
                    items: homeState.libraryItems[lib.id]!,
                    serverUrl: activeServerUrl,
                    token: token,
                    titleIcon: _iconForType(lib.collectionType),
                    onItemTap: (item) => _openItemAndRefresh(context, item),
                    onSeeAll: () =>
                        _openLibrary(context, lib, activeServerUrl, token),
                  ),
                ),
            ],

            // ── Account Card ──
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(pad, 40, pad, 32),
                child: AetherCard.simple(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          gradient: AppColors.accentGradient,
                          borderRadius: BorderRadius.circular(22),
                        ),
                        child: const Icon(
                          Icons.person_rounded,
                          color: AppColors.deepVoid,
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              userName,
                              style: const TextStyle(
                                color: AppColors.textPrimary,
                                fontWeight: FontWeight.w600,
                                fontSize: 15,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              authState.authResult?.server.serverName ?? '',
                              style: const TextStyle(
                                color: AppColors.textSecondary,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                      AetherButton.ghost(
                        label: '切换',
                        icon: Icons.swap_horiz_rounded,
                        compact: true,
                        onPressed: () => _switchAccount(context, ref),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  void _switchAccount(BuildContext context, WidgetRef ref) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('切换账号'),
        content: const Text('确定要退出当前账号并返回服务器选择页面吗？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(Translations.of(context).common.cancel),
          ),
          TextButton(
            onPressed: () async {
              Navigator.pop(ctx);
              ref.read(homeProvider.notifier).reset();
              await ref.read(authProvider.notifier).logout();
              if (context.mounted) {
                Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
                  AetherPageRoute(page: const ServerSelectionScreen(autoLogin: false)),
                  (route) => false,
                );
              }
            },
            child: const Text('确定'),
          ),
        ],
      ),
    );
  }

  IconData _iconForType(String type) {
    switch (type) {
      case 'movies':
        return Icons.movie_creation;
      case 'tvshows':
        return Icons.tv;
      case 'music':
        return Icons.music_note;
      default:
        return Icons.video_library;
    }
  }
  }

// ══════════════════════════════════════════════════
//  _SectionRow — 杂志感分类行
// ══════════════════════════════════════════════════
class _SectionRow extends StatefulWidget {
  final String title;
  final List<MediaItem> items;
  final String? serverUrl;
  final String? token;
  final IconData? titleIcon;
  final ValueChanged<MediaItem>? onItemTap;
  final VoidCallback? onSeeAll;

  const _SectionRow({
    required this.title,
    required this.items,
    this.serverUrl,
    this.token,
    this.titleIcon,
    this.onItemTap,
    this.onSeeAll,
  });

  @override
  State<_SectionRow> createState() => _SectionRowState();
}

class _SectionRowState extends State<_SectionRow> {
  final ScrollController _scrollController = ScrollController();

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pad = AetherBreakpoints.pagePadding(context);
    final cardH = AetherBreakpoints.isMobile(context) ? 180.0 : 220.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 分类标题
        Padding(
          padding: EdgeInsets.fromLTRB(pad, 28, pad, 14),
          child: Row(
            children: [
              Icon(
                widget.titleIcon ?? Icons.local_movies,
                size: 20,
                color: AppColors.celestialCyan,
              ),
              const SizedBox(width: 10),
              GestureDetector(
                onTap: widget.onSeeAll,
                child: Text(
                  widget.title,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                    letterSpacing: -0.2,
                  ),
                ),
              ),
              const Spacer(),
              if (widget.onSeeAll != null)
                MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    onTap: widget.onSeeAll,
                    child: const _SeeAllButton(),
                  ),
                ),
            ],
          ),
        ),
        // 卡片行
        SizedBox(
          height: cardH,
          child: ScrollArrows(
            scrollController: _scrollController,
            child: ListView.separated(
              controller: _scrollController,
              scrollDirection: Axis.horizontal,
              padding: EdgeInsets.symmetric(horizontal: pad),
              itemCount: widget.items.length,
              separatorBuilder: (_, __) =>
                  SizedBox(width: AetherBreakpoints.cardSpacing(context)),
              itemBuilder: (context, index) {
                final item = widget.items[index];
                final progress = item.userData?.progressPercent ?? 0;
                // 横向行内宽度不受限、高度由外层 SizedBox 固定，
                // 故自己给定宽度，海报填满标题行之外的剩余空间
                return SizedBox(
                  width: 152,
                  child: MediaCard(
                    item: item,
                    onTap: () {
                      if (widget.onItemTap != null) {
                        widget.onItemTap!(item);
                      } else {
                        openMediaItem(context, item);
                      }
                    },
                    imageHeaders: {
                      'X-Emby-Server': widget.serverUrl ?? '',
                      'X-Emby-Token': widget.token ?? '',
                    },
                    progress: progress > 0 ? progress : null,
                  ),
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}

// ══════════════════════════════════════════════════
//  _LibraryRow — 媒体库快捷入口（带封面与点击进入）
// ══════════════════════════════════════════════════
class _LibraryRow extends StatefulWidget {
  final List<MediaFolder> libraries;
  final Map<String, List<MediaItem>> libraryItems;
  final Map<String, int> libraryCounts;
  final String? serverUrl;
  final String? token;
  final ValueChanged<MediaFolder> onLibraryTap;

  const _LibraryRow({
    required this.libraries,
    required this.libraryItems,
    required this.libraryCounts,
    required this.onLibraryTap,
    this.serverUrl,
    this.token,
  });

  @override
  State<_LibraryRow> createState() => _LibraryRowState();
}

class _LibraryRowState extends State<_LibraryRow> {
  final ScrollController _scrollController = ScrollController();

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pad = AetherBreakpoints.pagePadding(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(pad, 28, pad, 14),
          child: Row(
            children: const [
              Icon(
                Icons.video_library,
                size: 20,
                color: AppColors.celestialCyan,
              ),
              SizedBox(width: 10),
              Text(
                '媒体库',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                  letterSpacing: -0.2,
                ),
              ),
            ],
          ),
        ),
        SizedBox(
          height: 112,
          child: ScrollArrows(
            scrollController: _scrollController,
            child: ListView.separated(
              controller: _scrollController,
              scrollDirection: Axis.horizontal,
              padding: EdgeInsets.symmetric(horizontal: pad),
              itemCount: widget.libraries.length,
              separatorBuilder: (_, __) => const SizedBox(width: 12),
              itemBuilder: (context, index) {
                final lib = widget.libraries[index];
                final coverUrl = ApiClient.libraryImageUrl(
                  lib,
                  fallbackItems: widget.libraryItems[lib.id],
                  serverUrl: widget.serverUrl,
                  token: widget.token,
                  maxWidth: 480,
                );
                final count = widget.libraryCounts[lib.id];
                final subtitle = count != null
                    ? '${_typeLabel(lib.collectionType)} · $count'
                    : _typeLabel(lib.collectionType);

                return SizedBox(
                  width: 206,
                  child: AetherCard.simple(
                    borderRadius: 12,
                    padding: EdgeInsets.zero,
                    onTap: () => widget.onLibraryTap(lib),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        if (coverUrl.isNotEmpty)
                          Image.network(
                            coverUrl,
                            fit: BoxFit.cover,
                            headers: ApiClient.sanitizeImageHeaders(),
                            errorBuilder: (_, __, ___) =>
                                const SizedBox.shrink(),
                          ),
                        DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Colors.black.withValues(
                                  alpha: coverUrl.isNotEmpty ? 0.18 : 0.0,
                                ),
                                AppColors.deepVoid.withValues(alpha: 0.88),
                              ],
                              stops: const [0.15, 1.0],
                            ),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.all(14),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Container(
                                width: 34,
                                height: 34,
                                decoration: BoxDecoration(
                                  color: AppColors.deepVoid
                                      .withValues(alpha: 0.65),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.12),
                                    width: 0.5,
                                  ),
                                ),
                                child: Icon(
                                  _iconForType(lib.collectionType),
                                  color: AppColors.celestialCyan,
                                  size: 18,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      lib.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: AppColors.textPrimary,
                                        fontSize: 14,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      subtitle,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: AppColors.textSecondary,
                                        fontSize: 11,
                                        fontFamily: 'DM Mono',
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ],
    );
  }

  String _typeLabel(String type) {
    switch (type) {
      case 'movies':
        return '电影';
      case 'tvshows':
        return '电视剧';
      case 'music':
        return '音乐';
      default:
        return '混合';
    }
  }

  IconData _iconForType(String type) {
    switch (type) {
      case 'movies':
        return Icons.movie_outlined;
      case 'tvshows':
        return Icons.tv_outlined;
      case 'music':
        return Icons.music_note_outlined;
      default:
        return Icons.video_library_outlined;
    }
  }
}


// ══════════════════════════════════════════════════
//  _SearchDialog — 搜索对话框
// ══════════════════════════════════════════════════

/// 弹出搜索对话框。
///
/// 抽为顶层函数，让 ShellScreen 的 Ctrl+K 搜索叠加层提交后也能复用
/// 同一套搜索实现，避免两处各写一份。
Future<void> showSearchDialog(
  BuildContext context, {
  String initialQuery = '',
}) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => _SearchDialog(initialQuery: initialQuery),
  );
}

class _SearchDialog extends ConsumerStatefulWidget {
  final String initialQuery;

  const _SearchDialog({this.initialQuery = ''});

  @override
  ConsumerState<_SearchDialog> createState() => _SearchDialogState();
}

class _SearchDialogState extends ConsumerState<_SearchDialog> {
  late final TextEditingController _controller;
  final _focusNode = FocusNode();

  String _query = '';
  List<SearchHint> _results = const [];
  bool _searching = false;
  String? _error;

  /// 结果缩略图经本地代理获取时需要转发的上游地址与令牌
  String? _serverUrl;
  String? _token;

  /// 输入防抖，避免每敲一个字符就发一次请求
  Timer? _debounce;
  static const _debounceDelay = Duration(milliseconds: 350);

  /// 请求序号：只采纳最后一次请求的结果，防止慢响应覆盖新查询
  int _requestSeq = 0;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialQuery);
    _query = widget.initialQuery;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _focusNode.requestFocus();
      // 由快捷键叠加层带入关键词时立即搜一次
      final term = widget.initialQuery.trim();
      if (term.isNotEmpty) _performSearch(term);
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    setState(() => _query = value);
    _debounce?.cancel();

    final term = value.trim();
    if (term.isEmpty) {
      setState(() {
        _results = const [];
        _searching = false;
        _error = null;
      });
      return;
    }
    _debounce = Timer(_debounceDelay, () => _performSearch(term));
  }

  Future<void> _performSearch(String term) async {
    final seq = ++_requestSeq;
    setState(() {
      _searching = true;
      _error = null;
    });

    try {
      final auth = ref.read(authProvider).authResult;
      final serverUrl = (auth?.serverUrl.isNotEmpty == true)
          ? auth!.serverUrl
          : await ref.read(storageServiceProvider).getServerUrl();
      if (auth == null || serverUrl == null || serverUrl.isEmpty) {
        throw Exception('未检测到有效登录会话，请重新登录服务器');
      }

      _serverUrl = serverUrl;
      _token = auth.token;

      final result = await ref.read(apiClientProvider).search(
            serverUrl: serverUrl,
            token: auth.token,
            userId: auth.user.id,
            term: term,
          );

      // 期间已发出更新的请求，丢弃这次过时的结果
      if (!mounted || seq != _requestSeq) return;
      setState(() {
        _results = result.searchHints;
        _searching = false;
      });
    } catch (e) {
      debugPrint('[search] failed: $e');
      if (!mounted || seq != _requestSeq) return;
      final detail = e.toString().replaceFirst('Exception: ', '');
      setState(() {
        _searching = false;
        _results = const [];
        _error = '搜索失败：$detail';
      });
    }
  }

  void _openResult(SearchHint hint) {
    final item = hint.toMediaItem();

    // 先捕获 Navigator：pop 之后 context 即失效，不能再用于 push
    final navigator = Navigator.of(context);
    navigator.pop();

    final Widget dest = detailPageFor(item);
    navigator.push(
      AetherPageRoute(page: dest, type: AetherTransitionType.slideFromRight),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: AppColors.nebulaDark,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 48),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560, maxHeight: 500),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // ── 搜索框 ──
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 12),
              child: TextField(
                controller: _controller,
                focusNode: _focusNode,
                style: const TextStyle(color: AppColors.textPrimary, fontSize: 15),
                decoration: InputDecoration(
                  hintText: '搜索电影、剧集、音乐…',
                  hintStyle: const TextStyle(color: AppColors.textTertiary),
                  prefixIcon: const Icon(Icons.search_rounded, color: AppColors.textSecondary, size: 20),
                  suffixIcon: _query.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.close_rounded, color: AppColors.textTertiary, size: 18),
                          onPressed: () {
                            _controller.clear();
                            _onChanged('');
                          },
                        )
                      : null,
                  filled: true,
                  fillColor: AppColors.stardust,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: AppColors.borderSubtle, width: 0.5),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: AppColors.celestialCyan, width: 1.5),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: AppColors.borderSubtle, width: 0.5),
                  ),
                ),
                textInputAction: TextInputAction.search,
                onChanged: _onChanged,
                onSubmitted: (v) {
                  _debounce?.cancel();
                  final term = v.trim();
                  if (term.isNotEmpty) _performSearch(term);
                },
              ),
            ),
            // ── 结果区域 ──
            Expanded(child: _buildResultArea()),
          ],
        ),
      ),
    );
  }

  /// 加载中 / 失败 / 无结果 / 有结果 四态
  Widget _buildResultArea() {
    if (_searching) {
      return const Center(
        child: SizedBox(
          width: 24,
          height: 24,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: AppColors.celestialCyan,
          ),
        ),
      );
    }

    if (_error != null) {
      return _buildMessage(
        Icons.error_outline,
        _error!,
        actionLabel: '重试',
        onAction: () {
          final term = _query.trim();
          if (term.isNotEmpty) _performSearch(term);
        },
      );
    }

    if (_query.trim().isEmpty) {
      return _buildMessage(Icons.search_rounded, '输入关键词搜索');
    }

    if (_results.isEmpty) {
      return _buildMessage(Icons.search_off_rounded, '没有找到「$_query」相关内容');
    }

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
      itemCount: _results.length,
      itemBuilder: (context, index) {
        final hint = _results[index];
        // 复用共享组件而非在本文件内联一份，避免与其它页面的搜索结果卡漂移
        return SearchHintCard(
          hint: hint,
          onTap: () => _openResult(hint),
          imageHeaders: {
            'X-Emby-Server': _serverUrl ?? '',
            'X-Emby-Token': _token ?? '',
          },
        );
      },
    );
  }

  Widget _buildMessage(
    IconData icon,
    String text, {
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 40, color: AppColors.textTertiary),
            const SizedBox(height: 12),
            Text(
              text,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.textTertiary, fontSize: 13),
            ),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 14),
              TextButton.icon(
                onPressed: onAction,
                icon: const Icon(Icons.refresh_rounded, size: 17),
                label: Text(actionLabel),
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.celestialCyan,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ══════════════════════════════════════════════════
//  _WatchHistoryRow — 首页历史观看快捷栏（16:9 横卡，点击直达续播）
// ══════════════════════════════════════════════════
class _WatchHistoryRow extends StatefulWidget {
  final List<MediaItem> items;
  final String serverUrl;
  final String? token;
  final ValueChanged<MediaItem> onPlayTap;
  final ValueChanged<MediaItem> onDetailTap;
  final VoidCallback onSeeAll;

  const _WatchHistoryRow({
    required this.items,
    required this.serverUrl,
    this.token,
    required this.onPlayTap,
    required this.onDetailTap,
    required this.onSeeAll,
  });

  @override
  State<_WatchHistoryRow> createState() => _WatchHistoryRowState();
}

class _WatchHistoryRowState extends State<_WatchHistoryRow> {
  final ScrollController _scrollController = ScrollController();

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pad = AetherBreakpoints.pagePadding(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(pad, 24, pad, 14),
          child: Row(
            children: [
              const Icon(
                Icons.history_rounded,
                size: 20,
                color: AppColors.loneOrange,
              ),
              const SizedBox(width: 10),
              GestureDetector(
                onTap: widget.onSeeAll,
                child: const Text(
                  '历史观看',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                    letterSpacing: -0.2,
                  ),
                ),
              ),
              const Spacer(),
              MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  onTap: widget.onSeeAll,
                  child: const _SeeAllButton(),
                ),
              ),
            ],
          ),
        ),
        if (widget.items.isEmpty)
          Padding(
            padding: EdgeInsets.symmetric(horizontal: pad),
            child: AetherCard.simple(
              borderRadius: 10,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              onTap: widget.onSeeAll,
              child: const Row(
                children: [
                  Icon(
                    Icons.history_toggle_off_rounded,
                    size: 18,
                    color: AppColors.textTertiary,
                  ),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      '暂无历史观看记录，播放影片后将自动记录在这里以便一键续播',
                      style: TextStyle(
                        color: AppColors.textTertiary,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          )
        else
          SizedBox(
            height: 176,
            child: ScrollArrows(
              scrollController: _scrollController,
              child: ListView.separated(
                controller: _scrollController,
                scrollDirection: Axis.horizontal,
                padding: EdgeInsets.symmetric(horizontal: pad),
                itemCount: widget.items.length.clamp(0, 15),
                separatorBuilder: (_, __) => const SizedBox(width: 12),
                itemBuilder: (context, index) {
                  final item = widget.items[index];
                  return _WatchHistoryCard(
                    item: item,
                    serverUrl: widget.serverUrl,
                    token: widget.token,
                    onPlayTap: () => widget.onPlayTap(item),
                    onDetailTap: () => widget.onDetailTap(item),
                  );
                },
              ),
            ),
          ),
      ],
    );
  }
}

class _WatchHistoryCard extends StatefulWidget {
  final MediaItem item;
  final String serverUrl;
  final String? token;
  final VoidCallback onPlayTap;
  final VoidCallback onDetailTap;

  const _WatchHistoryCard({
    required this.item,
    required this.serverUrl,
    this.token,
    required this.onPlayTap,
    required this.onDetailTap,
  });

  @override
  State<_WatchHistoryCard> createState() => _WatchHistoryCardState();
}

class _WatchHistoryCardState extends State<_WatchHistoryCard> {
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
      maxWidth: 440,
    );
    final statusText = formatWatchStatus(item);
    final timeAgo = formatRelativePlayedTime(ud?.lastPlayedDate);

    return SizedBox(
      width: 224,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: widget.onPlayTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            decoration: BoxDecoration(
              color: AppColors.lonePanel,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: _hovered
                    ? AppColors.loneOrange.withValues(alpha: 0.6)
                    : AppColors.loneHairline,
                width: 1,
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ── 16:9 画面缩略图 + 播放浮层 + 进度条 ──
                SizedBox(
                  height: 118,
                  width: double.infinity,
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
                                errorBuilder: (_, __, ___) => const Center(
                                  child: Icon(
                                    Icons.movie_outlined,
                                    color: AppColors.textTertiary,
                                    size: 30,
                                  ),
                                ),
                              )
                            : const Center(
                                child: Icon(
                                  Icons.movie_outlined,
                                  color: AppColors.textTertiary,
                                  size: 30,
                                ),
                              ),
                      ),
                      const DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Color(0x33000000),
                              Colors.transparent,
                              Color(0xCC0A0E14),
                            ],
                            stops: [0.0, 0.45, 1.0],
                          ),
                        ),
                      ),
                      // 中央悬停播放图标
                      AnimatedOpacity(
                        opacity: _hovered ? 1.0 : 0.72,
                        duration: const Duration(milliseconds: 160),
                        child: Center(
                          child: Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: _hovered
                                  ? AppColors.loneOrange
                                  : Colors.black.withValues(alpha: 0.55),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.3),
                              ),
                            ),
                            child: Icon(
                              Icons.play_arrow_rounded,
                              color:
                                  _hovered ? AppColors.deepVoid : Colors.white,
                              size: 22,
                            ),
                          ),
                        ),
                      ),
                      // 左下角观看进度标签
                      if (statusText.isNotEmpty)
                        Positioned(
                          left: 8,
                          bottom: 8,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.72),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              statusText,
                              style: TextStyle(
                                color: (ud?.played ?? false)
                                    ? AppColors.auroraGreen
                                    : AppColors.loneIvory,
                                fontSize: 10,
                                fontFamily: 'DM Mono',
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ),
                      // 右上角「详情」小按钮，方便直接进详情页选集/换源
                      Positioned(
                        top: 6,
                        right: 6,
                        child: Tooltip(
                          message: '查看详情',
                          child: GestureDetector(
                            onTap: widget.onDetailTap,
                            child: Container(
                              width: 26,
                              height: 26,
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.6),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: const Icon(
                                Icons.info_outline_rounded,
                                size: 15,
                                color: Colors.white70,
                              ),
                            ),
                          ),
                        ),
                      ),
                      // 底部播放进度条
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

                // ── 底部标题 + 相对时间 ──
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.displayTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 12.2,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              item.isEpisode &&
                                      item.name.isNotEmpty &&
                                      item.name != item.displayTitle
                                  ? item.name
                                  : (item.productionYear > 0
                                      ? '${item.productionYear}'
                                      : '点击快速续播'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: AppColors.textTertiary,
                                fontSize: 10.5,
                              ),
                            ),
                          ),
                          if (timeAgo.isNotEmpty) ...[
                            const SizedBox(width: 6),
                            Text(
                              timeAgo,
                              style: const TextStyle(
                                color: AppColors.textTertiary,
                                fontSize: 10,
                                fontFamily: 'DM Mono',
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ══════════════════════════════════════════════════
//  _CategoryFilterBar — 分类筛选标签栏
// ══════════════════════════════════════════════════
class _CategoryFilterBar extends StatefulWidget {
  final List<MediaFolder> libraries;
  final ValueChanged<String?> onFilterChanged;

  const _CategoryFilterBar({
    required this.libraries,
    required this.onFilterChanged,
  });

  @override
  State<_CategoryFilterBar> createState() => _CategoryFilterBarState();
}

class _CategoryFilterBarState extends State<_CategoryFilterBar> {
  String? _selected; // null = 全部

  @override
  Widget build(BuildContext context) {
    final pad = AetherBreakpoints.pagePadding(context);

    // 收集可用的分类类型
    final types = widget.libraries.map((l) => l.collectionType).toSet().toList();
    if (types.length <= 1) return const SizedBox.shrink();

    return Padding(
      padding: EdgeInsets.fromLTRB(pad, 16, pad, 8),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            _buildChip('全部', null),
            const SizedBox(width: 8),
            for (final type in types) ...[
              _buildChip(_typeLabel(type), type),
              const SizedBox(width: 8),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildChip(String label, String? type) {
    final isSelected = _selected == type;
    return GestureDetector(
      onTap: () {
        setState(() => _selected = type);
        widget.onFilterChanged(type);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected
              ? AppColors.celestialCyan.withValues(alpha: 0.15)
              : AppColors.stardust,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected
                ? AppColors.celestialCyan.withValues(alpha: 0.4)
                : AppColors.borderSubtle,
            width: isSelected ? 1.5 : 0.5,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isSelected ? AppColors.celestialCyan : AppColors.textSecondary,
            fontSize: 13,
            fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
          ),
        ),
      ),
    );
  }

  String _typeLabel(String type) {
    switch (type) {
      case 'movies':
        return '🎬 电影';
      case 'tvshows':
        return '📺 电视剧';
      case 'music':
        return '🎵 音乐';
      case 'boxsets':
        return '📦 合集';
      case 'homevideos':
      case 'musicvideos':
        return '🎞 视频';
      case '':
      case 'mixed':
        return '📁 混合';
      default:
        return '📁 $type';
    }
  }
}

// ══════════════════════════════════════════════════
//  _SeeAllButton — 查看全部按钮（hover 效果）
// ══════════════════════════════════════════════════
class _SeeAllButton extends StatefulWidget {
  const _SeeAllButton();

  @override
  State<_SeeAllButton> createState() => _SeeAllButtonState();
}

class _SeeAllButtonState extends State<_SeeAllButton> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        decoration: BoxDecoration(
          color: _isHovered ? AppColors.celestialCyan.withValues(alpha: 0.10) : Colors.transparent,
          borderRadius: BorderRadius.circular(AppColors.radiusSm),
        ),
        child: Text(
          '查看全部 →',
          style: TextStyle(
            fontSize: 10.9,
            color: _isHovered ? AppColors.celestialCyan : AppColors.textTertiary,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
    );
  }
}
