import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../i18n/strings.g.dart';
import '../models/media_models.dart';
import '../providers/auth_provider.dart';
import '../providers/home_provider.dart';
import '../theme/app_colors.dart';
import '../widgets/aether_page_route.dart';
import '../widgets/orbital_chrome.dart';
import '../widgets/noise_texture.dart';
import '../widgets/server_switcher.dart';
import 'home_tab.dart';
import 'phone_library_screen.dart';
import 'settings_tab.dart';
import 'tv_home_screen.dart';
import 'watch_history_screen.dart';

class ShellScreen extends ConsumerStatefulWidget {
  const ShellScreen({super.key});

  @override
  ConsumerState<ShellScreen> createState() => _ShellScreenState();
}

class _ShellScreenState extends ConsumerState<ShellScreen> {
  int _selectedIndex = 0;
  MediaFolder? _selectedLibrary;
  bool _sidebarCollapsed = false;
  final Map<String, GlobalKey<NavigatorState>> _navKeys = {};

  GlobalKey<NavigatorState> _navKeyFor(String id) =>
      _navKeys.putIfAbsent(id, () => GlobalKey<NavigatorState>());

  static const _tabs = [
    HomeTab(),
    PhoneLibraryScreen(),
    WatchHistoryPage(),
    SettingsTab(),
  ];

  final FocusNode _keyboardFocusNode = FocusNode();

  @override
  void dispose() {
    _keyboardFocusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Translations.of(context);
    final authState = ref.watch(authProvider);
    final serverName = authState.authResult?.server.serverName ?? 'EMBY';
    final userName = authState.authResult?.user.name ?? 'User';
    final token = authState.authResult?.token;
    final isCompact = MediaQuery.sizeOf(context).width < 720;

    Future<void> openSearch() async {
      await showSearchDialog(context);
    }

    Widget buildKeyboardShortcuts(Widget child) {
      return KeyboardListener(
        focusNode: _keyboardFocusNode,
        onKeyEvent: (event) {
          if (event is KeyDownEvent &&
              event.logicalKey == LogicalKeyboardKey.keyK &&
              (HardwareKeyboard.instance.isControlPressed ||
                  HardwareKeyboard.instance.isMetaPressed)) {
            openSearch();
          }
        },
        child: child,
      );
    }

    if (isCompact) {
      return buildKeyboardShortcuts(
        Scaffold(
          backgroundColor: AppColors.loneObsidian,
          body: Stack(
            children: [
              _tabs[_selectedIndex.clamp(0, _tabs.length - 1)],
              const Positioned.fill(child: NoiseTexture()),
            ],
          ),
          bottomNavigationBar: NavigationBar(
            backgroundColor: AppColors.lonePanel,
            indicatorColor: AppColors.loneOrange.withValues(alpha: 0.22),
            selectedIndex: _selectedIndex == 3 ? 3 : _selectedIndex.clamp(0, 1),
            onDestinationSelected: (i) {
              if (i == 2) {
                openSearch();
              } else if (i == 3) {
                setState(() {
                  _selectedLibrary = null;
                  _selectedIndex = 3;
                });
              } else {
                setState(() {
                  _selectedLibrary = null;
                  _selectedIndex = i;
                });
              }
            },
            destinations: [
              NavigationDestination(
                icon: const Icon(Icons.home_outlined),
                selectedIcon: const Icon(Icons.home, color: AppColors.loneOrange),
                label: t.home.title,
              ),
              const NavigationDestination(
                icon: Icon(Icons.grid_view_outlined),
                selectedIcon: Icon(Icons.grid_view, color: AppColors.loneOrange),
                label: '媒体库',
              ),
              const NavigationDestination(
                icon: Icon(Icons.search_outlined),
                selectedIcon: Icon(Icons.search, color: AppColors.loneOrange),
                label: '搜索',
              ),
              NavigationDestination(
                icon: const Icon(Icons.settings_outlined),
                selectedIcon:
                    const Icon(Icons.settings, color: AppColors.loneOrange),
                label: t.settings.title,
              ),
            ],
          ),
        ),
      );
    }

    final navId = _selectedLibrary != null
        ? 'lib_${_selectedLibrary!.id}'
        : 'tab_$_selectedIndex';
    final activeNavKey = _navKeyFor(navId);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final nestedNav = activeNavKey.currentState;
        if (nestedNav != null && nestedNav.canPop()) {
          nestedNav.pop();
          return;
        }
        if (_selectedLibrary != null || _selectedIndex != 0) {
          setState(() {
            _selectedLibrary = null;
            _selectedIndex = 0;
          });
        }
      },
      child: buildKeyboardShortcuts(
        Scaffold(
          backgroundColor: AppColors.loneObsidian,
          body: Stack(
            children: [
              Row(
                children: [
                  // ── 宇航控制台侧边栏 ──
                  _OrbitalSidebar(
                    collapsed: _sidebarCollapsed,
                    selectedIndex: _selectedLibrary == null ? _selectedIndex : -1,
                    selectedLibraryId: _selectedLibrary?.id,
                    serverName: serverName,
                    userName: userName,
                    homeLabel: t.home.title,
                    settingsLabel: t.settings.title,
                    onToggleCollapse: () {
                      setState(() => _sidebarCollapsed = !_sidebarCollapsed);
                    },
                    onTabSelected: (i) {
                      final targetKey = _navKeyFor('tab_$i').currentState;
                      if (_selectedLibrary == null &&
                          _selectedIndex == i &&
                          targetKey != null &&
                          targetKey.canPop()) {
                        targetKey.popUntil((r) => r.isFirst);
                        return;
                      }
                      setState(() {
                        _selectedLibrary = null;
                        _selectedIndex = i;
                      });
                    },
                    onOpenSettings: () => setState(() {
                      _selectedLibrary = null;
                      _selectedIndex = 3;
                    }),
                    onSearch: openSearch,
                    onTvMode: () {
                      Navigator.of(context, rootNavigator: true).push(
                        AetherPageRoute(
                          page: const TvHomeScreen(),
                          type: AetherTransitionType.fadeScale,
                        ),
                      );
                    },
                    onLibrarySelected: (lib) {
                      final targetKey =
                          _navKeyFor('lib_${lib.id}').currentState;
                      if (_selectedLibrary?.id == lib.id &&
                          targetKey != null &&
                          targetKey.canPop()) {
                        targetKey.popUntil((r) => r.isFirst);
                        return;
                      }
                      setState(() {
                        _selectedLibrary = lib;
                        _selectedIndex = 1;
                      });
                    },
                  ),
                  // ── 主内容区 ──
                  Expanded(
                    child: Navigator(
                      key: activeNavKey,
                      onGenerateRoute: (settings) {
                        final Widget page = _selectedLibrary != null
                            ? LibraryContentPage(
                                lib: _selectedLibrary!,
                                token: token,
                                onBack: () => setState(() {
                                  _selectedLibrary = null;
                                  _selectedIndex = 0;
                                }),
                              )
                            : _tabs[_selectedIndex.clamp(0, _tabs.length - 1)];
                        return MaterialPageRoute(
                          builder: (_) => page,
                          settings: settings,
                        );
                      },
                    ),
                  ),
                ],
              ),
              const Positioned.fill(child: NoiseTexture()),
            ],
          ),
        ),
      ),
    );
  }
}

// ════════════════════════════════════════════════════════════════
//  宇航控制台侧边栏（AETHER / TERMINAL 铭牌头）
// ════════════════════════════════════════════════════════════════
class _OrbitalSidebar extends ConsumerWidget {
  const _OrbitalSidebar({
    required this.collapsed,
    required this.selectedIndex,
    required this.selectedLibraryId,
    required this.serverName,
    required this.userName,
    required this.homeLabel,
    required this.settingsLabel,
    required this.onToggleCollapse,
    required this.onTabSelected,
    required this.onOpenSettings,
    this.onSearch,
    this.onTvMode,
    this.onLibrarySelected,
  });

  final bool collapsed;
  final int selectedIndex;
  final String? selectedLibraryId;
  final String serverName;
  final String userName;
  final String homeLabel;
  final String settingsLabel;
  final VoidCallback onToggleCollapse;
  final ValueChanged<int> onTabSelected;
  final VoidCallback onOpenSettings;
  final VoidCallback? onSearch;
  final VoidCallback? onTvMode;
  final ValueChanged<MediaFolder>? onLibrarySelected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final homeState = ref.watch(homeProvider);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      width: collapsed ? 72 : 244,
      decoration: const BoxDecoration(
        color: AppColors.lonePanel,
        border: Border(
          right: BorderSide(color: AppColors.loneHairline, width: 1),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ── 1. AETHER / TERMINAL 发光星环铭牌头 ──
          AetherTerminalHeader(
            collapsed: collapsed,
            onToggleCollapse: onToggleCollapse,
          ),

          const SizedBox(height: 12),

          // ── 2. 核心主导航（固定，无重复花哨图标） ──
          Padding(
            padding: EdgeInsets.symmetric(horizontal: collapsed ? 10 : 12),
            child: Column(
              children: [
                _PrimaryNavItem(
                  collapsed: collapsed,
                  indexCode: '01',
                  icon: Icons.home_outlined,
                  activeIcon: Icons.home_rounded,
                  label: homeLabel,
                  isActive: selectedIndex == 0,
                  onTap: () => onTabSelected(0),
                ),
                const SizedBox(height: 4),
                _PrimaryNavItem(
                  collapsed: collapsed,
                  indexCode: '02',
                  icon: Icons.search_rounded,
                  activeIcon: Icons.search_rounded,
                  label: '搜索',
                  trailingTag: 'CTRL+K',
                  isActive: false,
                  onTap: onSearch ?? () {},
                ),
                const SizedBox(height: 4),
                _PrimaryNavItem(
                  collapsed: collapsed,
                  indexCode: '03',
                  icon: Icons.history_rounded,
                  activeIcon: Icons.history_rounded,
                  label: '历史观看',
                  isActive: selectedIndex == 2 && selectedLibraryId == null,
                  onTap: () => onTabSelected(2),
                ),
                const SizedBox(height: 4),
                _PrimaryNavItem(
                  collapsed: collapsed,
                  indexCode: '04',
                  icon: Icons.folder_outlined,
                  activeIcon: Icons.folder_rounded,
                  label: '全部媒体库',
                  isActive: selectedIndex == 1 && selectedLibraryId == null,
                  onTap: () => onTabSelected(1),
                ),
                const SizedBox(height: 4),
                _PrimaryNavItem(
                  collapsed: collapsed,
                  indexCode: '05',
                  icon: Icons.connected_tv_outlined,
                  activeIcon: Icons.connected_tv_rounded,
                  label: 'TV 大屏模式',
                  isActive: false,
                  onTap: onTvMode ?? () {},
                ),
              ],
            ),
          ),

          // ── 分隔线 ──
          Padding(
            padding: EdgeInsets.fromLTRB(
              collapsed ? 14 : 16,
              14,
              collapsed ? 14 : 16,
              8,
            ),
            child: collapsed
                ? const Divider(height: 1, color: AppColors.loneHairline)
                : Row(
                    children: [
                      Text(
                        'MEDIA ARCHIVES',
                        style: TextStyle(
                          fontSize: 10,
                          fontFamily: 'DM Mono',
                          fontWeight: FontWeight.w600,
                          letterSpacing: 1.4,
                          color: AppColors.loneIvory.withValues(alpha: 0.36),
                        ),
                      ),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Divider(height: 1, color: AppColors.loneHairline),
                      ),
                    ],
                  ),
          ),

          // ── 3. 媒体库清单（独立裁剪滚动，绝不遮挡底部用户区） ──
          Expanded(
            child: ClipRect(
              child: ListView.separated(
                padding: EdgeInsets.fromLTRB(
                  collapsed ? 10 : 12,
                  2,
                  collapsed ? 10 : 12,
                  12,
                ),
                itemCount: homeState.libraries.length,
                separatorBuilder: (_, __) => const SizedBox(height: 2),
                itemBuilder: (context, index) {
                  final lib = homeState.libraries[index];
                  final count = homeState.libraryCounts[lib.id];
                  final isActive = selectedLibraryId == lib.id;
                  return _ArchiveLibraryRow(
                    collapsed: collapsed,
                    icon: _iconForLibrary(lib),
                    name: lib.name,
                    count: count,
                    isActive: isActive,
                    onTap: () => onLibrarySelected?.call(lib),
                  );
                },
              ),
            ),
          ),

          // ── 4. 底部独立服务器 & 用户遥测区（严格 1px 边框隔离，杜绝堆叠） ──
          _SidebarTelemetryFooter(
            collapsed: collapsed,
            serverName: serverName,
            userName: userName,
            settingsLabel: settingsLabel,
            onOpenSettings: onOpenSettings,
          ),
        ],
      ),
    );
  }

  /// 根据媒体库类型和名称自动匹配有辨识度的单色线框图标
  IconData _iconForLibrary(MediaFolder lib) {
    final nameLower = lib.name.toLowerCase();
    if (nameLower.contains('动漫') ||
        nameLower.contains('番剧') ||
        nameLower.contains('动画') ||
        nameLower.contains('anime')) {
      return Icons.auto_awesome_outlined;
    }
    if (nameLower.contains('4k') ||
        nameLower.contains('原盘') ||
        nameLower.contains('remux') ||
        nameLower.contains('hdr')) {
      return Icons.hd_outlined;
    }
    if (nameLower.contains('纪录') || nameLower.contains('doc')) {
      return Icons.public_outlined;
    }
    if (nameLower.contains('综艺') || nameLower.contains('show')) {
      return Icons.theater_comedy_outlined;
    }
    if (nameLower.contains('收藏') || nameLower.contains('精选')) {
      return Icons.bookmark_border_rounded;
    }
    switch (lib.collectionType) {
      case 'movies':
        return Icons.local_movies_outlined;
      case 'tvshows':
        return Icons.live_tv_outlined;
      case 'music':
        return Icons.library_music_outlined;
      case 'boxsets':
        return Icons.collections_bookmark_outlined;
      default:
        return Icons.video_library_outlined;
    }
  }
}

/// 侧边栏主导航行（支持 01/02/03 编号 + 宇航橙左侧激活竖条 + 细线框）
class _PrimaryNavItem extends StatefulWidget {
  final bool collapsed;
  final String indexCode;
  final IconData icon;
  final IconData activeIcon;
  final String label;
  final String? trailingTag;
  final bool isActive;
  final VoidCallback onTap;

  const _PrimaryNavItem({
    required this.collapsed,
    required this.indexCode,
    required this.icon,
    required this.activeIcon,
    required this.label,
    this.trailingTag,
    required this.isActive,
    required this.onTap,
  });

  @override
  State<_PrimaryNavItem> createState() => _PrimaryNavItemState();
}

class _PrimaryNavItemState extends State<_PrimaryNavItem> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final active = widget.isActive;
    final fg = active
        ? AppColors.loneIvory
        : _hovered
            ? AppColors.loneIvory.withValues(alpha: 0.88)
            : AppColors.textSecondary;

    final box = MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          height: 38,
          decoration: BoxDecoration(
            color: active
                ? AppColors.loneOrange.withValues(alpha: 0.12)
                : _hovered
                    ? AppColors.lonePanelElevated
                    : Colors.transparent,
            borderRadius: BorderRadius.circular(4),
            border: Border.all(
              color: active
                  ? AppColors.loneOrange.withValues(alpha: 0.55)
                  : _hovered
                      ? Colors.white.withValues(alpha: 0.08)
                      : Colors.transparent,
              width: 1,
            ),
          ),
          child: Stack(
            children: [
              // 激活态左侧 3px 宇航橙竖条
              if (active)
                Positioned(
                  left: 0,
                  top: 0,
                  bottom: 0,
                  child: Container(
                    width: 3,
                    decoration: const BoxDecoration(
                      color: AppColors.loneOrange,
                      borderRadius: BorderRadius.horizontal(
                        left: Radius.circular(3),
                      ),
                    ),
                  ),
                ),
              Center(
                child: widget.collapsed
                    ? Icon(
                        active ? widget.activeIcon : widget.icon,
                        size: 20,
                        color: active ? AppColors.loneOrange : fg,
                      )
                    : Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 11),
                        child: Row(
                          children: [
                            Icon(
                              active ? widget.activeIcon : widget.icon,
                              size: 17,
                              color: active ? AppColors.loneIvory : fg,
                            ),
                            const SizedBox(width: 9),
                            Text(
                              widget.indexCode,
                              style: TextStyle(
                                fontSize: 10.5,
                                fontFamily: 'DM Mono',
                                color: active
                                    ? AppColors.loneOrange
                                    : AppColors.textTertiary,
                              ),
                            ),
                            const SizedBox(width: 7),
                            Expanded(
                              child: Text(
                                widget.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight:
                                      active ? FontWeight.w600 : FontWeight.w500,
                                  letterSpacing: 0.3,
                                  color: fg,
                                ),
                              ),
                            ),
                            if (widget.trailingTag != null)
                              Text(
                                '[${widget.trailingTag}]',
                                style: TextStyle(
                                  fontSize: 9.5,
                                  fontFamily: 'DM Mono',
                                  color: AppColors.loneIvory
                                      .withValues(alpha: 0.36),
                                ),
                              ),
                          ],
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );

    return widget.collapsed
        ? Tooltip(message: widget.label, child: box)
        : box;
  }
}

/// 媒体库清单条目（单色线框图标 + 完整库名 + 等宽 `[数量]` 徽标）
class _ArchiveLibraryRow extends StatefulWidget {
  final bool collapsed;
  final IconData icon;
  final String name;
  final int? count;
  final bool isActive;
  final VoidCallback onTap;

  const _ArchiveLibraryRow({
    required this.collapsed,
    required this.icon,
    required this.name,
    this.count,
    required this.isActive,
    required this.onTap,
  });

  @override
  State<_ArchiveLibraryRow> createState() => _ArchiveLibraryRowState();
}

class _ArchiveLibraryRowState extends State<_ArchiveLibraryRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final active = widget.isActive;
    final fg = active
        ? AppColors.loneIvory
        : _hovered
            ? AppColors.loneIvory.withValues(alpha: 0.9)
            : AppColors.textSecondary;

    final row = MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 130),
          height: 36,
          decoration: BoxDecoration(
            color: active
                ? AppColors.loneOrange.withValues(alpha: 0.12)
                : _hovered
                    ? AppColors.lonePanelElevated
                    : Colors.transparent,
            borderRadius: BorderRadius.circular(4),
            border: Border.all(
              color: active
                  ? AppColors.loneOrange.withValues(alpha: 0.45)
                  : Colors.transparent,
              width: 1,
            ),
          ),
          child: Stack(
            children: [
              if (active)
                Positioned(
                  left: 0,
                  top: 0,
                  bottom: 0,
                  child: Container(
                    width: 3,
                    color: AppColors.loneOrange,
                  ),
                ),
              Center(
                child: widget.collapsed
                    ? Icon(
                        widget.icon,
                        size: 19,
                        color: active ? AppColors.loneOrange : fg,
                      )
                    : Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 11),
                        child: Row(
                          children: [
                            Icon(
                              widget.icon,
                              size: 16,
                              color: active ? AppColors.loneOrange : fg,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                widget.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12.8,
                                  fontWeight: active
                                      ? FontWeight.w600
                                      : FontWeight.w400,
                                  color: fg,
                                ),
                              ),
                            ),
                            if (widget.count != null && widget.count! > 0) ...[
                              const SizedBox(width: 6),
                              Text(
                                '[${widget.count}]',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontFamily: 'DM Mono',
                                  color: active
                                      ? AppColors.loneOrange
                                      : AppColors.textTertiary,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );

    return Tooltip(
      message: widget.count != null
          ? '${widget.name} (${widget.count})'
          : widget.name,
      waitDuration: const Duration(milliseconds: 450),
      child: row,
    );
  }
}

/// 侧边栏底部独立「EMBY // ONLINE + 用户头像 + 设置」遥测卡片
class _SidebarTelemetryFooter extends StatelessWidget {
  final bool collapsed;
  final String serverName;
  final String userName;
  final String settingsLabel;
  final VoidCallback onOpenSettings;

  const _SidebarTelemetryFooter({
    required this.collapsed,
    required this.serverName,
    required this.userName,
    required this.settingsLabel,
    required this.onOpenSettings,
  });

  @override
  Widget build(BuildContext context) {
    final initial = userName.isNotEmpty ? userName[0].toUpperCase() : 'A';
    final displayServer =
        serverName.isNotEmpty ? serverName.toUpperCase() : 'EMBY';

    return Container(
      decoration: const BoxDecoration(
        color: Color(0xFF12151B),
        border: Border(
          top: BorderSide(color: AppColors.loneHairline, width: 1),
        ),
      ),
      padding: EdgeInsets.symmetric(
        horizontal: collapsed ? 8 : 14,
        vertical: 12,
      ),
      child: collapsed
          ? Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ServerSwitcher(
                  offset: const Offset(56, -80),
                  child: Tooltip(
                    message: '$displayServer · $userName',
                    child: _buildAvatar(initial, size: 32),
                  ),
                ),
                const SizedBox(height: 10),
                IconButton(
                  icon: const Icon(
                    Icons.settings_outlined,
                    size: 19,
                    color: AppColors.textSecondary,
                  ),
                  tooltip: settingsLabel,
                  onPressed: onOpenSettings,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints.tightFor(
                    width: 34,
                    height: 34,
                  ),
                ),
              ],
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 第一行：EMBY // ONLINE 状态条（点击切换服务器）
                ServerSwitcher(
                  offset: const Offset(230, -140),
                  child: Row(
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: AppColors.loneTeal,
                          boxShadow: [
                            BoxShadow(
                              color: AppColors.loneTeal.withValues(alpha: 0.55),
                              blurRadius: 6,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '$displayServer // ONLINE',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 10.5,
                            fontFamily: 'DM Mono',
                            letterSpacing: 0.8,
                            color: AppColors.loneIvory.withValues(alpha: 0.65),
                          ),
                        ),
                      ),
                      Icon(
                        Icons.unfold_more_rounded,
                        size: 14,
                        color: AppColors.loneIvory.withValues(alpha: 0.35),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                // 第二行：用户头像 + 用户名 + 右侧设置图标
                Row(
                  children: [
                    _buildAvatar(initial, size: 30),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        userName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppColors.loneIvory,
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(
                        Icons.settings_outlined,
                        size: 18,
                        color: AppColors.textSecondary,
                      ),
                      tooltip: settingsLabel,
                      onPressed: onOpenSettings,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints.tightFor(
                        width: 32,
                        height: 32,
                      ),
                    ),
                  ],
                ),
              ],
            ),
    );
  }

  Widget _buildAvatar(String initial, {double size = 30}) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: const Color(0xFF232833),
        borderRadius: BorderRadius.circular(5),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.14),
          width: 1,
        ),
      ),
      child: Center(
        child: Text(
          initial,
          style: const TextStyle(
            color: AppColors.loneIvory,
            fontSize: 13,
            fontWeight: FontWeight.w700,
            fontFamily: 'DM Mono',
          ),
        ),
      ),
    );
  }
}
