// ══════════════════════════════════════════════════════════════════════════════
//  tv_home_screen.dart — Android TV 全屏主界面
// ══════════════════════════════════════════════════════════════════════════════
//
//  专为大屏 TV 设计的沉浸式首页，支持 D-Pad 焦点导航。
//  布局自上而下：顶部导航栏 → 推荐横幅 → 最近更新 → 媒体库 → 热门动漫
//
//  依赖:
//    - Riverpod (ConsumerStatefulWidget)
//    - AppColors 色彩系统 (Celestial Glow Theme)
//    - homeProvider / authProvider 数据层
//    - MediaItem / MediaFolder 模型
// ══════════════════════════════════════════════════════════════════════════════

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../theme/app_colors.dart';
import '../providers/home_provider.dart';
import '../providers/auth_provider.dart';
import '../services/api_client.dart';
import '../models/media_models.dart';
import '../utils/media_navigation.dart';
import '../widgets/aether_page_route.dart';
import 'phone_library_screen.dart';
import 'tv_search_overlay.dart';

// ══════════════════════════════════════════════════════════════════════════════
//  TV 主界面
// ══════════════════════════════════════════════════════════════════════════════

class TvHomeScreen extends ConsumerStatefulWidget {
  const TvHomeScreen({super.key});

  @override
  ConsumerState<TvHomeScreen> createState() => _TvHomeScreenState();
}

class _TvHomeScreenState extends ConsumerState<TvHomeScreen> {
  // ── 时钟定时器 ──
  Timer? _clockTimer;
  String _clockText = '';

  /// 远端 Emby 服务器真实地址，**仅用于请求头**。
  ///
  /// 图片 URL 一律走本地代理（见 ApiClient.imageProxyUrl），本字段供代理
  /// 转发到上游 Emby。把两者混用同一字段，正是此前 TV 首页图片地址
  /// 被覆盖而出错的根因。
  String _embyServerUrl = '';

  /// 图片请求所需的代理转发头
  Map<String, String> get _imageHeaders => {
        'Accept': 'image/*',
        'X-Emby-Server': _embyServerUrl,
        'X-Emby-Token': ref.read(authProvider).authResult?.token ?? '',
      };

  // ── 顶部导航栏 ──
  final List<_TabItem> _tabs = [
    _TabItem(label: '主页', icon: Icons.home_rounded),
    _TabItem(label: '电影', icon: Icons.movie_rounded),
    _TabItem(label: '剧集', icon: Icons.tv_rounded),
    _TabItem(label: '动漫', icon: Icons.animation_rounded),
    _TabItem(label: '设置', icon: Icons.settings_rounded),
  ];
  int _activeTabIndex = 0;

  // ── 焦点节点 (用于 D-Pad 导航) ──
  final FocusNode _scaffoldFocusNode = FocusNode();
  final FocusNode _bannerFocusNode = FocusNode();
  final List<FocusNode> _cardFocusNodes = [];
  final List<FocusNode> _libraryFocusNodes = [];
  final List<FocusNode> _tabFocusNodes = [];

  /// 「退出 TV 模式」按钮的焦点节点与高亮状态
  final FocusNode _exitFocusNode = FocusNode();
  bool _exitFocused = false;

  @override
  void initState() {
    super.initState();
    _updateClock();
    _clockTimer = Timer.periodic(const Duration(seconds: 60), (_) => _updateClock());

    // 初始化 tab 焦点节点
    for (int i = 0; i < _tabs.length; i++) {
      _tabFocusNodes.add(FocusNode());
    }

    // 加载数据。
    // 先取远端 Emby 地址再拉数据：图片请求头必须在首次渲染时就绪，
    // 否则带空头的请求失败后，NetworkImage 不会因 headers 变化而重新解析
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadEmbyServerUrl();
      ref.read(homeProvider.notifier).loadAll();
    });
  }

  Future<void> _loadEmbyServerUrl() async {
    final url = await ref.read(storageServiceProvider).getServerUrl();
    if (mounted && url != null) setState(() => _embyServerUrl = url);
  }

  /// 更新时钟显示 (HH:mm 格式)
  void _updateClock() {
    final now = DateTime.now();
    setState(() {
      _clockText =
          '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
    });
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    _scaffoldFocusNode.dispose();
    _bannerFocusNode.dispose();
    for (final node in _cardFocusNodes) {
      node.dispose();
    }
    for (final node in _libraryFocusNodes) {
      node.dispose();
    }
    for (final node in _tabFocusNodes) {
      node.dispose();
    }
    _exitFocusNode.dispose();
    super.dispose();
  }

  // ── D-Pad 按键处理 ──
  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }

    // Esc 与遥控器返回键退出 TV 模式。
    // 桌面端没有系统返回键，若界面上再没有退出入口，用户会被困在本页
    if (event.logicalKey == LogicalKeyboardKey.escape ||
        event.logicalKey == LogicalKeyboardKey.goBack ||
        event.logicalKey == LogicalKeyboardKey.browserBack) {
      _exitTvMode();
      return KeyEventResult.handled;
    }

    // 方向键依赖 Flutter 内置 FocusTraversalGroup 处理焦点路由
    return KeyEventResult.ignored;
  }

  /// 退出 TV 模式，返回进入前的界面
  void _exitTvMode() {
    final navigator = Navigator.of(context);
    if (navigator.canPop()) {
      navigator.pop();
    }
  }

  // ── 导航到媒体详情 ──
  void _navigateToItem(MediaItem item) => openMediaItem(context, item);

  @override
  Widget build(BuildContext context) {
    final homeState = ref.watch(homeProvider);
    final authState = ref.watch(authProvider);

    return Scaffold(
      backgroundColor: AppColors.deepVoid,
      body: Focus(
        focusNode: _scaffoldFocusNode,
        autofocus: true,
        onKeyEvent: _handleKeyEvent,
        child: FocusTraversalGroup(
          child: Stack(
            children: [
              // ── 主内容区 ──
              _buildMainContent(homeState, authState),
            ],
          ),
        ),
      ),
    );
  }

  // ════════════════════════════════════════════════════════════════════════════
  //  主内容区 (可滚动)
  // ════════════════════════════════════════════════════════════════════════════

  Widget _buildMainContent(HomeState homeState, AuthState authState) {
    return Column(
      children: [
        // ── 顶部导航栏 ──
        _buildTopBar(authState),

        // ── 可滚动内容 ──
        Expanded(
          child: _buildTabContent(homeState),
        ),
      ],
    );
  }

  Widget _buildTabContent(HomeState homeState) {
    switch (_activeTabIndex) {
      case 0: // 主页
        return _buildHomeTab(homeState);
      case 1: // 电影
        return _buildLibraryTab(homeState, 'movies', '电影');
      case 2: // 剧集
        return _buildLibraryTab(homeState, 'tvshows', '剧集');
      case 3: // 动漫
        return _buildAnimeTab(homeState);
      case 4: // 设置
        return _buildSettingsTab();
      default:
        return _buildHomeTab(homeState);
    }
  }

  Widget _buildHomeTab(HomeState homeState) {
    return SingleChildScrollView(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 24),
          // ── 推荐横幅 ──
          _buildFeaturedBanner(homeState),
          const SizedBox(height: 36),
          // ── 最近更新 ──
          if (homeState.resumeItems.isNotEmpty)
            _TvSection(
              title: '最近更新',
              child: _TvMediaRow(
                items: homeState.resumeItems,
                focusNodes: _cardFocusNodes,
                onItemTap: _navigateToItem,
                imageHeaders: _imageHeaders,
              ),
            ),
          const SizedBox(height: 36),
          // ── 媒体库 ──
          if (homeState.libraries.isNotEmpty)
            _TvSection(
              title: '媒体库',
              child: _TvLibraryRow(
                libraries: homeState.libraries,
                libraryItems: homeState.libraryItems,
                libraryCounts: homeState.libraryCounts,
                serverUrl: _embyServerUrl,
                token: ref.read(authProvider).authResult?.token,
                focusNodes: _libraryFocusNodes,
              ),
            ),
          const SizedBox(height: 36),
          // ── 热门动漫 ──
          if (_getAnimeItems(homeState).isNotEmpty)
            _TvSection(
              title: '热门动漫',
              child: _TvMediaRow(
                items: _getAnimeItems(homeState),
                onItemTap: _navigateToItem,
                imageHeaders: _imageHeaders,
              ),
            ),
          const SizedBox(height: 80),
        ],
      ),
    );
  }

  Widget _buildLibraryTab(HomeState homeState, String collectionType, String title) {
    // 查找对应类型的库
    MediaFolder? targetLib;
    for (final lib in homeState.libraries) {
      if (lib.collectionType == collectionType) {
        targetLib = lib;
        break;
      }
    }
    final items = targetLib != null ? (homeState.libraryItems[targetLib.id] ?? <MediaItem>[]) : <MediaItem>[];

    return SingleChildScrollView(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 24),
          if (items.isNotEmpty)
            _TvSection(
              title: title,
              child: _TvMediaRow(
                items: items,
                onItemTap: _navigateToItem,
                imageHeaders: _imageHeaders,
              ),
            )
          else
            const Center(
              child: Padding(
                padding: EdgeInsets.only(top: 100),
                child: Text(
                  '暂无内容',
                  style: TextStyle(
                    color: AppColors.textTertiary,
                    fontSize: 16,
                  ),
                ),
              ),
            ),
          const SizedBox(height: 80),
        ],
      ),
    );
  }

  Widget _buildAnimeTab(HomeState homeState) {
    final animeItems = _getAnimeItems(homeState);

    return SingleChildScrollView(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 24),
          if (animeItems.isNotEmpty)
            _TvSection(
              title: '热门动漫',
              child: _TvMediaRow(
                items: animeItems,
                onItemTap: _navigateToItem,
                imageHeaders: _imageHeaders,
              ),
            )
          else
            const Center(
              child: Padding(
                padding: EdgeInsets.only(top: 100),
                child: Text(
                  '暂无动漫内容',
                  style: TextStyle(
                    color: AppColors.textTertiary,
                    fontSize: 16,
                  ),
                ),
              ),
            ),
          const SizedBox(height: 80),
        ],
      ),
    );
  }

  Widget _buildSettingsTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 56, vertical: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '设置',
            style: TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
              letterSpacing: -0.5,
            ),
          ),
          const SizedBox(height: 32),
          // 播放设置
          _buildSettingsGroup('播放', [
            _buildSettingsRow('自动播放下一集', '当前集结束后自动播放下一集', true),
            _buildSettingsRow('硬件加速', '使用 GPU 进行视频解码', true),
          ]),
          const SizedBox(height: 24),
          // 外观设置
          _buildSettingsGroup('外观', [
            _buildSettingsRow('深色模式', '界面主题颜色方案', true, value: '深色'),
            _buildSettingsRow('噪点纹理', '界面元素启用噪点效果', true),
          ]),
          const SizedBox(height: 24),
          // 网络设置
          _buildSettingsGroup('网络', [
            _buildSettingsRow('远程访问', '允许通过互联网连接服务器', false),
            _buildSettingsRow('带宽限制', '远程播放时的最大带宽', true, value: '自动'),
          ]),
          const SizedBox(height: 24),
          // 关于
          _buildSettingsGroup('关于', [
            _buildSettingsRow('版本', '', false, value: 'v1.0.0-dev'),
            _buildSettingsRow('架构', '', false, value: 'Flutter + MPV (Direct Emby)'),
          ]),
          const SizedBox(height: 24),
          // 退出 TV 模式
          _buildSettingsGroup('退出', [_buildExitTvRow()]),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  /// 「退出 TV 模式」行 —— 可被遥控器 D-Pad 聚焦并激活。
  ///
  /// 不能只依赖 Esc / 返回键：桌面端用户看不到任何可退出的提示，
  /// 遥控器用户也需要一个显式的可聚焦目标。
  Widget _buildExitTvRow() {
    return Focus(
      focusNode: _exitFocusNode,
      onFocusChange: (focused) => setState(() => _exitFocused = focused),
      onKeyEvent: (node, event) {
        if (event is! KeyDownEvent) return KeyEventResult.ignored;
        final key = event.logicalKey;
        if (key == LogicalKeyboardKey.select ||
            key == LogicalKeyboardKey.enter ||
            key == LogicalKeyboardKey.numpadEnter ||
            key == LogicalKeyboardKey.space ||
            key == LogicalKeyboardKey.gameButtonA) {
          _exitTvMode();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: GestureDetector(
        onTap: _exitTvMode,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          decoration: BoxDecoration(
            color: _exitFocused
                ? AppColors.celestialCyan.withValues(alpha: 0.12)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(AppColors.radiusSm),
            border: Border.all(
              color: _exitFocused
                  ? AppColors.celestialCyan
                  : AppColors.borderSubtle,
              width: _exitFocused ? 1.5 : 0.5,
            ),
          ),
          child: Row(
            children: [
              Icon(
                Icons.logout_rounded,
                size: 20,
                color: _exitFocused
                    ? AppColors.celestialCyan
                    : AppColors.textSecondary,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '退出 TV 模式',
                      style: TextStyle(
                        color: _exitFocused
                            ? AppColors.textPrimary
                            : AppColors.textSecondary,
                        fontSize: 15,
                        fontWeight: _exitFocused ? FontWeight.w600 : FontWeight.w400,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      '返回标准界面（也可按 Esc 或遥控器返回键）',
                      style: TextStyle(
                        color: AppColors.textTertiary,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSettingsGroup(String title, List<Widget> children) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title.toUpperCase(),
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            letterSpacing: 1.2,
            color: AppColors.celestialCyan,
          ),
        ),
        const SizedBox(height: 12),
        Container(
          decoration: BoxDecoration(
            color: AppColors.nebulaDark,
            borderRadius: BorderRadius.circular(AppColors.radiusLg),
            border: Border.all(color: AppColors.borderSubtle),
          ),
          child: Column(
            children: children,
          ),
        ),
      ],
    );
  }

  Widget _buildSettingsRow(String label, String description, bool isToggle, {String? value}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      decoration: const BoxDecoration(
        border: Border(
          bottom: BorderSide(color: AppColors.borderSubtle, width: 0.5),
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 15,
                    fontWeight: FontWeight.w400,
                  ),
                ),
                if (description.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    description,
                    style: const TextStyle(
                      color: AppColors.textTertiary,
                      fontSize: 12,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (value != null)
            Text(
              value,
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 14,
              ),
            ),
          if (isToggle && value == null)
            Container(
              width: 44,
              height: 24,
              decoration: BoxDecoration(
                color: AppColors.celestialCyan,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Align(
                alignment: Alignment.centerRight,
                child: Container(
                  width: 18,
                  height: 18,
                  margin: const EdgeInsets.only(right: 3),
                  decoration: const BoxDecoration(
                    color: AppColors.deepVoid,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  // ── 获取动漫项目 ──
  List<MediaItem> _getAnimeItems(HomeState homeState) {
    // 查找动漫类型的 library（不限 collectionType，兼容混合分类动漫库）
    for (final lib in homeState.libraries) {
      final lower = lib.name.toLowerCase();
      if (lower.contains('动漫') ||
          lower.contains('番剧') ||
          lower.contains('动画') ||
          lower.contains('anime')) {
        return homeState.libraryItems[lib.id] ?? [];
      }
    }
    return [];
  }

  // ════════════════════════════════════════════════════════════════════════════
  //  顶部导航栏
  // ════════════════════════════════════════════════════════════════════════════

  Widget _buildTopBar(AuthState authState) {
    return Container(
      padding: const EdgeInsets.only(top: 24, bottom: 16, left: 56, right: 56),
      height: 80,
      child: Row(
        children: [
          // ── Logo ──
          ShaderMask(
            shaderCallback: (bounds) => const LinearGradient(
              colors: [AppColors.celestialCyan, AppColors.novaPurple],
            ).createShader(bounds),
            child: const Text(
              'AETHER',
              style: TextStyle(
                fontSize: 19.6,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.5,
                color: Colors.white, // ShaderMask 会替换颜色
              ),
            ),
          ),

          const SizedBox(width: 48),

          // ── Tab 导航按钮 ──
          Row(
            children: List.generate(_tabs.length, (index) {
              final isActive = _activeTabIndex == index;
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: Focus(
                  focusNode: _tabFocusNodes[index],
                  child: GestureDetector(
                    onTap: () {
                      setState(() => _activeTabIndex = index);
                      // TODO: 实现对应 tab 的内容切换
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 20, vertical: 8),
                      decoration: BoxDecoration(
                        gradient: isActive
                            ? const LinearGradient(
                                colors: [AppColors.celestialCyan, AppColors.novaPurple],
                              )
                            : null,
                        color: isActive ? null : Colors.transparent,
                        borderRadius: BorderRadius.circular(24),
                      ),
                      child: Text(
                        _tabs[index].label,
                        style: TextStyle(
                          fontSize: 12.3,
                          fontWeight:
                              isActive ? FontWeight.w600 : FontWeight.w500,
                          color: isActive
                              ? AppColors.deepVoid
                              : AppColors.textSecondary,
                        ),
                      ),
                    ),
                  ),
                ),
              );
            }),
          ),

          const Spacer(),

          // ── 搜索图标 ──
          Focus(
            child: GestureDetector(
              onTap: () {
                TvSearchOverlay.show(context);
              },
              child: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: AppColors.borderSubtle,
                    width: 1,
                  ),
                ),
                child: const Icon(
                  Icons.search_rounded,
                  color: AppColors.textSecondary,
                  size: 20,
                ),
              ),
            ),
          ),

          const SizedBox(width: 16),

          // ── 时钟 ──
          Text(
            _clockText,
            style: const TextStyle(
              fontFamily: 'DM Mono',
              fontSize: 11.9,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  // ════════════════════════════════════════════════════════════════════════════
  //  推荐横幅 (21:9 比例)
  // ════════════════════════════════════════════════════════════════════════════

  Widget _buildFeaturedBanner(HomeState homeState) {
    final featuredItem =
        homeState.resumeItems.isNotEmpty ? homeState.resumeItems.first : null;
    final token = ref.read(authProvider).authResult?.token;
    final imageUrl = featuredItem != null
        ? ApiClient.heroImageUrl(
            featuredItem,
            serverUrl: _embyServerUrl,
            token: token,
            maxWidth: 960,
          )
        : '';

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 56),
      child: Focus(
        focusNode: _bannerFocusNode,
        onKeyEvent: (node, event) {
          if (featuredItem != null &&
              event is KeyDownEvent &&
              (event.logicalKey == LogicalKeyboardKey.select ||
                  event.logicalKey == LogicalKeyboardKey.enter ||
                  event.logicalKey == LogicalKeyboardKey.numpadEnter ||
                  event.logicalKey == LogicalKeyboardKey.gameButtonA)) {
            playOrOpenMediaItem(context, featuredItem);
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: Builder(
          builder: (context) {
            final isFocused = Focus.of(context).hasFocus;
            return AnimatedScale(
              scale: isFocused ? 1.01 : 1.0,
              duration: const Duration(milliseconds: 200),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(24),
                  border: isFocused
                      ? Border.all(
                          color: AppColors.celestialCyan,
                          width: 3,
                        )
                      : null,
                  boxShadow: isFocused
                      ? [
                          BoxShadow(
                            color:
                                AppColors.celestialCyan.withValues(alpha: 0.3),
                            blurRadius: 20,
                            spreadRadius: 2,
                          ),
                        ]
                      : null,
                ),
                child: AspectRatio(
                  aspectRatio: 21 / 9,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(24),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        // ── 背景图 / 渐变占位 ──
                        if (imageUrl.isNotEmpty && featuredItem != null)
                          Image.network(
                            imageUrl,
                            fit: BoxFit.cover,
                            headers: ApiClient.sanitizeImageHeaders(),
                            errorBuilder: (_, __, ___) =>
                                _buildPlaceholderGradient(),
                          )
                        else
                          _buildPlaceholderGradient(),

                        // ── 左侧暗色渐变遮罩 ──
                        Container(
                          decoration: const BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.centerLeft,
                              end: Alignment.centerRight,
                              colors: [
                                Color(0xD90A0E14), // 85% deepVoid
                                Colors.transparent,
                              ],
                              stops: [0.0, 0.6],
                            ),
                          ),
                        ),

                        // ── 底部渐变遮罩 ──
                        Container(
                          decoration: const BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Colors.transparent,
                                Color(0x800A0E14), // 50% deepVoid
                              ],
                              stops: [0.5, 1.0],
                            ),
                          ),
                        ),

                        // ── 内容区域 (左下方) ──
                        if (featuredItem != null)
                          Positioned(
                            left: 48,
                            bottom: 36,
                            right: 200,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                // 推荐观看徽章
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 12, vertical: 4),
                                decoration: BoxDecoration(
                                  color: AppColors.celestialCyan
                                      .withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: AppColors.celestialCyan
                                          .withValues(alpha: 0.3),
                                      width: 1,
                                    ),
                                  ),
                                  child: const Text(
                                    '推荐观看',
                                    style: TextStyle(
                                      fontSize: 10.1,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.celestialCyan,
                                    ),
                                  ),
                                ),

                                const SizedBox(height: 12),

                                // 标题
                                Text(
                                  featuredItem.isEpisode
                                      ? featuredItem.seriesName
                                      : featuredItem.name,
                                  style: const TextStyle(
                                    fontSize: 28,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.textPrimary,
                                    letterSpacing: -0.5,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),

                                const SizedBox(height: 8),

                                // 简介
                                Text(
                                  featuredItem.overview.isNotEmpty
                                      ? featuredItem.overview
                                      : '暂无简介',
                                  style: const TextStyle(
                                    fontSize: 14,
                                    color: AppColors.textSecondary,
                                    height: 1.5,
                                  ),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),

                                const SizedBox(height: 16),

                                // 播放按钮
                                GestureDetector(
                                  onTap: () =>
                                      playOrOpenMediaItem(context, featuredItem),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 28, vertical: 10),
                                    decoration: BoxDecoration(
                                      gradient: const LinearGradient(
                                        colors: [AppColors.celestialCyan, AppColors.novaPurple],
                                      ),
                                      borderRadius: BorderRadius.circular(28),
                                      boxShadow: [
                                        BoxShadow(
                                          color: AppColors.celestialCyan.withValues(alpha: 0.35),
                                          blurRadius: 20,
                                          offset: const Offset(0, 4),
                                        ),
                                      ],
                                    ),
                                    child: const Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.play_arrow_rounded,
                                          color: AppColors.deepVoid,
                                          size: 20,
                                        ),
                                        SizedBox(width: 8),
                                        Text(
                                          '立即播放',
                                          style: TextStyle(
                                            fontSize: 12.3,
                                            fontWeight: FontWeight.w600,
                                            color: AppColors.deepVoid,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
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
          },
        ),
      ),
    );
  }

  /// 渐变占位背景
  Widget _buildPlaceholderGradient() {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AppColors.nebulaDark,
            AppColors.stardust,
            AppColors.nebulaDark,
          ],
        ),
      ),
    );
  }
}

// ══════════════════════════════════════════════════════════════════════════════
//  _TabItem — 导航栏 Tab 数据
// ══════════════════════════════════════════════════════════════════════════════

class _TabItem {
  final String label;
  final IconData icon;

  const _TabItem({required this.label, required this.icon});
}

// ══════════════════════════════════════════════════════════════════════════════
//  _TvSection — TV 章节组件 (标题 + 3px 渐变线)
// ══════════════════════════════════════════════════════════════════════════════

class _TvSection extends StatelessWidget {
  final String title;
  final Widget child;

  const _TvSection({required this.title, required this.child});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ── 标题栏 ──
        Padding(
          padding: const EdgeInsets.only(left: 56, bottom: 10),
          child: Row(
            children: [
              // 3px 强调色渐变线
              Container(
                width: 3,
                height: 18,
                decoration: BoxDecoration(
                  gradient: AppColors.accentGradient,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 10),
              Text(
                title,
                style: const TextStyle(
                  fontSize: 16.8,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                  letterSpacing: -0.3,
                ),
              ),
            ],
          ),
        ),

        // ── 内容 ──
        child,
      ],
    );
  }
}

// ══════════════════════════════════════════════════════════════════════════════
//  _TvMediaRow — TV 媒体卡片横向滚动行
// ══════════════════════════════════════════════════════════════════════════════

class _TvMediaRow extends StatelessWidget {
  final List<MediaItem> items;
  final List<FocusNode>? focusNodes;
  final Function(MediaItem) onItemTap;

  /// 代理转发所需的头（X-Emby-Server / X-Emby-Token）；缺失则海报 502
  final Map<String, String> imageHeaders;

  const _TvMediaRow({
    required this.items,
    this.focusNodes,
    required this.onItemTap,
    this.imageHeaders = const {},
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 320,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 56),
        itemCount: items.length,
        separatorBuilder: (_, __) => const SizedBox(width: 18),
        itemBuilder: (context, index) {
          final item = items[index];
          final focusNode =
              focusNodes != null && index < focusNodes!.length
                  ? focusNodes![index]
                  : null;
          return _TvMediaCard(
            item: item,
            focusNode: focusNode,
            isFirst: index == 0,
            onTap: () => onItemTap(item),
            imageHeaders: imageHeaders,
          );
        },
      ),
    );
  }
}

// ══════════════════════════════════════════════════════════════════════════════
//  _TvMediaCard — 单个 TV 媒体卡片 (190px 宽, 2:3 海报)
// ══════════════════════════════════════════════════════════════════════════════

class _TvMediaCard extends StatelessWidget {
  final MediaItem item;
  final FocusNode? focusNode;
  final bool isFirst;
  final VoidCallback onTap;

  /// 代理转发所需的头；缺失则海报请求被代理拒绝(502)
  final Map<String, String> imageHeaders;

  const _TvMediaCard({
    required this.item,
    this.focusNode,
    this.isFirst = false,
    required this.onTap,
    this.imageHeaders = const {},
  });

  @override
  Widget build(BuildContext context) {
    final headerServer = imageHeaders['X-Emby-Server'] ?? '';
    final headerToken = imageHeaders['X-Emby-Token'];
    final imageUrl = ApiClient.posterImageUrl(
      item,
      serverUrl: headerServer.isNotEmpty ? headerServer : null,
      token: headerToken,
      maxWidth: 320,
    );

    return SizedBox(
      width: 190,
      child: Focus(
        focusNode: focusNode,
        autofocus: isFirst,
        onKeyEvent: (node, event) {
          if (event is KeyDownEvent &&
              (event.logicalKey == LogicalKeyboardKey.select ||
                  event.logicalKey == LogicalKeyboardKey.enter ||
                  event.logicalKey == LogicalKeyboardKey.numpadEnter ||
                  event.logicalKey == LogicalKeyboardKey.gameButtonA)) {
            onTap();
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: Builder(
          builder: (context) {
            final isFocused = Focus.of(context).hasFocus;
            return GestureDetector(
              onTap: onTap,
              child: AnimatedScale(
                scale: isFocused ? 1.08 : 1.0,
                duration: const Duration(milliseconds: 300),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // ── 海报 (2:3 比例) ──
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 300),
                      width: 190,
                      height: 285, // 2:3 ratio (190 * 1.5)
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(16),
                        border: isFocused
                            ? Border.all(
                                color: AppColors.celestialCyan,
                                width: 3,
                              )
                            : null,
                        boxShadow: isFocused
                            ? [
                                AppColors.glowCyan(blur: 24, spread: 4),
                              ]
                            : [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.4),
                                  blurRadius: 12,
                                  offset: const Offset(0, 4),
                                ),
                              ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            // 海报背景
                            Container(
                              color: AppColors.stardust,
                              child: imageUrl.isNotEmpty
                                  ? Image.network(
                                      imageUrl,
                                      fit: BoxFit.cover,
                                      headers: ApiClient.sanitizeImageHeaders(),
                                      errorBuilder: (_, __, ___) =>
                                          _buildPosterPlaceholder(),
                                    )
                                  : _buildPosterPlaceholder(),
                            ),

                            // 底部渐变遮罩
                            Positioned(
                              bottom: 0,
                              left: 0,
                              right: 0,
                              height: 80,
                              child: Container(
                                decoration: const BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    colors: [
                                      Colors.transparent,
                                      Color(0xCC0A0E14),
                                    ],
                                  ),
                                ),
                              ),
                            ),

                            // 类型标签 (右上角)
                            Positioned(
                              top: 12,
                              right: 12,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color:
                                      AppColors.deepVoid.withValues(alpha: 0.8),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  item.isSeries
                                      ? '剧集'
                                      : item.isMovie
                                          ? '电影'
                                          : '影片',
                                  style: const TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.celestialCyan,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                    const SizedBox(height: 10),

                    // ── 标题 ──
                    Text(
                      item.name,
                      style: const TextStyle(
                        fontSize: 12.9,
                        fontWeight: FontWeight.w500,
                        color: AppColors.textPrimary,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),

                    const SizedBox(height: 2),

                    // ── 年份 ──
                    if (item.productionYear > 0)
                      Text(
                        '${item.productionYear}',
                        style: const TextStyle(
                          fontFamily: 'DM Mono',
                          fontSize: 10.5,
                          color: AppColors.textTertiary,
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  /// 海报占位图
  Widget _buildPosterPlaceholder() {
    return Container(
      color: AppColors.stardust,
      child: const Center(
        child: Icon(
          Icons.movie_rounded,
          color: AppColors.textTertiary,
          size: 48,
        ),
      ),
    );
  }
}

// ══════════════════════════════════════════════════════════════════════════════
//  _TvLibraryRow — 媒体库卡片横向滚动行
// ══════════════════════════════════════════════════════════════════════════════

class _TvLibraryRow extends StatelessWidget {
  final List<MediaFolder> libraries;
  final Map<String, List<MediaItem>> libraryItems;
  final Map<String, int> libraryCounts;
  final String serverUrl;
  final String? token;
  final List<FocusNode> focusNodes;

  const _TvLibraryRow({
    required this.libraries,
    required this.libraryItems,
    required this.libraryCounts,
    required this.serverUrl,
    this.token,
    required this.focusNodes,
  });

  @override
  Widget build(BuildContext context) {
    // 确保 focusNodes 数量足够
    while (focusNodes.length < libraries.length) {
      focusNodes.add(FocusNode());
    }

    return SizedBox(
      height: 180,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 56),
        itemCount: libraries.length,
        separatorBuilder: (_, __) => const SizedBox(width: 18),
        itemBuilder: (context, index) {
          final lib = libraries[index];
          final itemCount =
              libraryCounts[lib.id] ?? libraryItems[lib.id]?.length ?? 0;
          final coverUrl = ApiClient.libraryImageUrl(
            lib,
            fallbackItems: libraryItems[lib.id],
            serverUrl: serverUrl,
            token: token,
            maxWidth: 600,
          );
          return _TvLibraryCard(
            library: lib,
            index: index,
            itemCount: itemCount,
            coverUrl: coverUrl,
            serverUrl: serverUrl,
            token: token,
            focusNode: focusNodes[index],
            isFirst: index == 0,
          );
        },
      ),
    );
  }
}

// ══════════════════════════════════════════════════════════════════════════════
//  _TvLibraryCard — 单个媒体库卡片 (260px 宽, 16:9 比例)
// ══════════════════════════════════════════════════════════════════════════════

class _TvLibraryCard extends StatelessWidget {
  final MediaFolder library;
  final int index;
  final int itemCount;
  final String coverUrl;
  final String serverUrl;
  final String? token;
  final FocusNode focusNode;
  final bool isFirst;

  const _TvLibraryCard({
    required this.library,
    required this.index,
    required this.itemCount,
    required this.coverUrl,
    required this.serverUrl,
    this.token,
    required this.focusNode,
    this.isFirst = false,
  });

  /// 根据库类型获取对应图标
  IconData _getLibraryIcon(String collectionType) {
    switch (collectionType) {
      case 'movies':
        return Icons.movie_rounded;
      case 'tvshows':
        return Icons.tv_rounded;
      case 'music':
        return Icons.music_note_rounded;
      default:
        return Icons.folder_rounded;
    }
  }

  /// 获取库类型的渐变色
  LinearGradient _getLibraryGradient(int index) {
    final colors = AppColors.gradientPalette;
    final startColor = colors[index % colors.length];
    final endColor = colors[(index + 3) % colors.length];
    return LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [startColor, endColor],
    );
  }

  void _openLibrary(BuildContext context) {
    Navigator.of(context).push(
      AetherPageRoute(
        page: LibraryContentPage(
          lib: library,
          serverUrl: serverUrl,
          token: token,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 260,
      height: 146, // 16:9 ratio (260 / 16 * 9)
      child: Focus(
        focusNode: focusNode,
        autofocus: isFirst,
        onKeyEvent: (node, event) {
          if (event is KeyDownEvent &&
              (event.logicalKey == LogicalKeyboardKey.select ||
                  event.logicalKey == LogicalKeyboardKey.enter ||
                  event.logicalKey == LogicalKeyboardKey.numpadEnter ||
                  event.logicalKey == LogicalKeyboardKey.gameButtonA)) {
            _openLibrary(context);
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: Builder(
          builder: (context) {
            final isFocused = Focus.of(context).hasFocus;
            return GestureDetector(
              onTap: () => _openLibrary(context),
              child: AnimatedScale(
                scale: isFocused ? 1.05 : 1.0,
                duration: const Duration(milliseconds: 300),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    border: isFocused
                        ? Border.all(
                            color: AppColors.celestialCyan,
                            width: 3,
                          )
                        : null,
                    boxShadow: isFocused
                        ? [
                            AppColors.glowCyan(blur: 20, spread: 2),
                          ]
                        : [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.3),
                              blurRadius: 8,
                              offset: const Offset(0, 2),
                            ),
                          ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        // ── 渐变背景 + 媒体库封面 ──
                        Container(
                          decoration: BoxDecoration(
                            gradient: _getLibraryGradient(index),
                          ),
                        ),
                        if (coverUrl.isNotEmpty)
                          Image.network(
                            coverUrl,
                            fit: BoxFit.cover,
                            headers: ApiClient.sanitizeImageHeaders(),
                            errorBuilder: (_, __, ___) =>
                                const SizedBox.shrink(),
                          ),

                        // ── 底部渐变遮罩 ──
                        Positioned(
                          bottom: 0,
                          left: 0,
                          right: 0,
                          height: 80,
                          child: Container(
                            decoration: const BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  Colors.transparent,
                                  Color(0xCC0A0E14),
                                ],
                              ),
                            ),
                          ),
                        ),

                        // ── 内容区域 ──
                        Positioned(
                          left: 20,
                          bottom: 20,
                          right: 20,
                          child: Row(
                            children: [
                              // 图标
                              Container(
                                width: 44,
                                height: 44,
                                decoration: BoxDecoration(
                                  color:
                                      AppColors.deepVoid.withValues(alpha: 0.6),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Icon(
                                  _getLibraryIcon(library.collectionType),
                                  color: AppColors.celestialCyan,
                                  size: 28,
                                ),
                              ),

                              const SizedBox(width: 12),

                              // 名称和数量
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      library.name,
                                      style: const TextStyle(
                                        fontSize: 16.1,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.textPrimary,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      '$itemCount 部内容',
                                      style: const TextStyle(
                                        fontFamily: 'DM Mono',
                                        fontSize: 10.5,
                                        color: AppColors.textTertiary,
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
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
