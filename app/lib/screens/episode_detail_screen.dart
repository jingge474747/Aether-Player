import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../theme/app_colors.dart';
import '../widgets/aether_page_route.dart';
import '../widgets/meta_chip.dart';
import '../theme/app_breakpoints.dart';
import '../widgets/diamond_badge.dart';
import '../widgets/pill_button.dart';
import '../widgets/media_info_card.dart';
import '../widgets/track_selector.dart';
import '../widgets/aether_dropdown.dart';
import '../models/media_models.dart';
import '../providers/auth_provider.dart';
import '../services/api_client.dart';
import 'player_page.dart';
import 'series_detail_screen.dart';

/// Episode Detail Page — shown when viewing a specific episode.
///
/// Displays a hero image, episode metadata (SxxExx label, series name, etc.),
/// overview, cast & crew, playback technical info (video / audio / subtitle
/// streams via [MediaInfoCard] / [TechDetailCard] / [TrackSelector]), user
/// progress, and a prominent play button via [PillButton].
///
/// On desktop (≥1200px) a dual-column layout is used: content on the left,
/// a sticky control panel on the right. On mobile/tablet the original
/// single-column scrollable layout is preserved.
class EpisodeDetailScreen extends ConsumerStatefulWidget {
  final MediaItem item;

  const EpisodeDetailScreen({super.key, required this.item});

  @override
  ConsumerState<EpisodeDetailScreen> createState() =>
      _EpisodeDetailScreenState();
}

class _EpisodeDetailScreenState extends ConsumerState<EpisodeDetailScreen> {
  MediaItem? _detailItem;
  MediaStreamInfo? _streamInfo;
  bool _overviewExpanded = false;
  String _embyServerUrl = '';

  int _selectedSourceIndex = 0;

  /// null 表示跟随引擎默认；-1（仅字幕）表示关闭字幕；>= 0 表示对应轨道索引
  int? _selectedAudioIndex;
  int? _selectedSubtitleIndex;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  // ── Data loading ──────────────────────────────────────────────────────

  Future<void> _loadData() async {
    final auth = ref.read(authProvider).authResult;
    final token = auth?.token;
    final serverUrl = (auth?.serverUrl.isNotEmpty == true)
        ? auth!.serverUrl
        : await ref.read(storageServiceProvider).getServerUrl();
    if (mounted) {
      setState(() {
        _embyServerUrl = serverUrl ?? ApiClient.activeServerUrl;
      });
    }
    if (token == null || serverUrl == null || serverUrl.isEmpty) return;

    final userId = auth?.user.id ?? '';
    final api = ref.read(apiClientProvider);

    api
        .getItemDetail(
          serverUrl: serverUrl,
          token: token,
          userId: userId,
          itemId: widget.item.id,
        )
        .then((detail) {
          if (mounted) setState(() => _detailItem = detail);
        })
        .catchError((_) {});

    try {
      final info = await api.getPlaybackInfo(
        serverUrl: serverUrl,
        token: token,
        userId: userId,
        itemId: widget.item.id,
      );
      if (mounted) setState(() => _streamInfo = info);
    } catch (_) {
      // silently ignore
    }
  }

  // ── Helpers ───────────────────────────────────────────────────────────

  MediaItem get _item => _detailItem ?? widget.item;

  MediaSource? get _primarySource {
    final sources = _streamInfo?.mediaSources;
    if (sources == null || sources.isEmpty) return null;
    final idx = _selectedSourceIndex.clamp(0, sources.length - 1);
    return sources[idx];
  }

  List<MediaStream> get _audioStreams =>
      _primarySource?.mediaStreams.where((s) => s.isAudio).toList() ?? [];

  List<MediaStream> get _subtitleStreams =>
      _primarySource?.mediaStreams.where((s) => s.isSubtitle).toList() ?? [];

  String _formatSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';
    }
    return '${(bytes / 1024 / 1024 / 1024).toStringAsFixed(2)} GB';
  }

  // ── Launch player with selected track indices ─────────────────────────

  Future<void> _launchPlayer() async {
    final ud = _item.userData;
    final startAtMs =
        (ud != null && ud.playbackPositionTicks > 0 && !ud.played)
            ? ud.playbackPositionTicks ~/ 10000
            : 0;

    await Navigator.of(context, rootNavigator: true).push(MaterialPageRoute(
      builder: (_) => PlayerPage(
        itemId: _item.id,
        title: _item.displayTitle,
        startAtMs: startAtMs,
        mediaSourceId: _primarySource?.id,
        audioTrackIndex: _selectedAudioIndex,
        subtitleTrackIndex: _selectedSubtitleIndex,
        // 自动播放下一集所需；为空时传 null 以跳过无意义的剧集查询
        seriesId: _item.seriesId.isNotEmpty ? _item.seriesId : null,
        seasonId: _item.seasonId.isNotEmpty ? _item.seasonId : null,
        item: _item,
      ),
    ));
    if (mounted) {
      _loadData();
    }
  }

  // ── Build ─────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final token = ref.watch(authProvider).authResult?.token;

    return Scaffold(
      backgroundColor: AppColors.bgPrimary,
      body: LayoutBuilder(
        builder: (context, constraints) {
          final isDesktop = AetherBreakpoints.isDesktop(context);
          if (isDesktop) {
            return _buildDesktopLayout(token);
          }
          return _buildMobileLayout(token);
        },
      ),
    );
  }

  // ══════════════════════════════════════════════════════════════════════
  //  Desktop dual-column layout
  // ══════════════════════════════════════════════════════════════════════

  Widget _buildDesktopLayout(String? token) {
    final padding = AetherBreakpoints.pagePadding(context);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ── Left column: scrollable content ─────────────────────────────
        Expanded(
          child: CustomScrollView(
            slivers: [
              // Back button bar
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(padding, 16, padding, 0),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: AppColors.nebulaDark,
                        border: Border.all(color: AppColors.borderSubtle, width: 1),
                        borderRadius: BorderRadius.circular(AppColors.radiusSm),
                      ),
                      child: IconButton(
                        iconSize: 19,
                        icon: const Icon(Icons.arrow_back_rounded,
                            color: AppColors.textSecondary),
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                    ),
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: _buildDesktopContent(token, padding),
              ),
            ],
          ),
        ),

        const SizedBox(width: 32),

        // ── Right column: sticky control panel ──────────────────────────
        SizedBox(
          width: 360,
          child: Padding(
            padding: EdgeInsets.fromLTRB(0, 16, padding, 16),
            child: _buildControlPanel(),
          ),
        ),
      ],
    );
  }

  Widget _buildDesktopContent(String? token, double padding) {
    return Padding(
      padding: EdgeInsets.fromLTRB(padding, 0, padding, 48),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 16:9 cover image
          _buildCoverImage(token),
          const SizedBox(height: 20),

          // Breadcrumb
          _buildBreadcrumb(),
          const SizedBox(height: 8),

          // Title section
          _buildTitleSection(),
          const SizedBox(height: 16),

          // Meta chips
          _buildMetaChips(),
          const SizedBox(height: 20),

          // Series info card
          _buildSeriesCard(),
          const SizedBox(height: 20),

          // Overview
          _buildOverviewSection(),

          // Cast & crew
          _buildCastSection(),

          // User progress
          _buildUserProgressSection(),
        ],
      ),
    );
  }

  // ══════════════════════════════════════════════════════════════════════
  //  Mobile / tablet single-column layout
  // ══════════════════════════════════════════════════════════════════════

  Widget _buildMobileLayout(String? token) {
    return CustomScrollView(
      slivers: [
        _buildHeroAppBar(token),
        SliverToBoxAdapter(child: _buildMobileContent(token)),
      ],
    );
  }

  Widget _buildMobileContent(String? token) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 48),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildBreadcrumb(),
          const SizedBox(height: 8),
          _buildTitleSection(),
          const SizedBox(height: 16),
          _buildMetaChips(),
          const SizedBox(height: 20),
          _buildPlayButton(),
          const SizedBox(height: 28),
          _buildSeriesCard(),
          const SizedBox(height: 20),
          _buildOverviewSection(),
          _buildCastSection(),

          // Control panel at bottom on mobile
          const SizedBox(height: 24),
          _buildControlPanel(),
          const SizedBox(height: 24),

          _buildUserProgressSection(),
        ],
      ),
    );
  }

  // ── Hero App Bar (mobile only) ────────────────────────────────────────

  Widget _buildHeroAppBar(String? token) {
    final heroUrl = ApiClient.heroImageUrl(
      _item,
      serverUrl: _embyServerUrl,
      token: token,
      maxWidth: 800,
    );
    return SliverAppBar(
      expandedHeight: 320,
      pinned: true,
      backgroundColor: AppColors.bgPrimary,
      leading: IconButton(
        icon: const Icon(Icons.arrow_back_rounded,
            color: AppColors.textPrimary),
        onPressed: () => Navigator.of(context).pop(),
      ),
      flexibleSpace: FlexibleSpaceBar(
        background: Stack(
          fit: StackFit.expand,
          children: [
            // Background image
            if (heroUrl.isNotEmpty)
              Image.network(
                heroUrl,
                fit: BoxFit.cover,
                headers: ApiClient.sanitizeImageHeaders(),
                errorBuilder: (_, __, ___) => _fallbackImage(),
              )
            else
              _fallbackImage(),

            // Gradient overlay
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.transparent,
                    Color(0x88000000),
                    AppColors.bgPrimary,
                  ],
                  stops: [0.3, 0.7, 1.0],
                ),
              ),
            ),

            // Diamond badge — series logo at bottom-left
            Positioned(
              left: 20,
              bottom: 20,
              child: DiamondBadge(
                title: _item.seriesName.isNotEmpty
                    ? _item.seriesName
                    : _item.name,
                size: 56,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Cover Image (desktop) ────────────────────────────────────────────

  Widget _buildCoverImage(String? token) {
    final coverUrl = ApiClient.heroImageUrl(
      _item,
      serverUrl: _embyServerUrl,
      token: token,
      maxWidth: 960,
    );
    return AspectRatio(
      aspectRatio: 16 / 9,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppColors.radiusLg),
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Image / fallback
              if (coverUrl.isNotEmpty)
                Image.network(
                  coverUrl,
                  fit: BoxFit.cover,
                  headers: ApiClient.sanitizeImageHeaders(),
                  errorBuilder: (_, __, ___) => _fallbackImage(),
                )
              else
                _fallbackImage(),

              // Gradient overlay at bottom
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.transparent,
                      Color(0x66000000),
                    ],
                    stops: [0.5, 1.0],
                  ),
                ),
              ),

              // Centered play button (visible on hover via mouse region)
              Center(
                child: _HoverPlayButton(
                  onPressed: () {
                    _launchPlayer();
                  },
                ),
              ),

              // Diamond badge
              Positioned(
                left: 16,
                bottom: 16,
                child: DiamondBadge(
                  title: _item.seriesName.isNotEmpty
                      ? _item.seriesName
                      : _item.name,
                  size: 48,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Breadcrumb ────────────────────────────────────────────────────────

  Widget _buildBreadcrumb() {
    final parts = <String>[];
    if (_item.seriesName.isNotEmpty) parts.add(_item.seriesName);
    if (_item.parentIndexNumber > 0) {
      parts.add('S${_item.parentIndexNumber.toString().padLeft(2, '0')}');
    }
    if (_item.indexNumber > 0) {
      parts.add('E${_item.indexNumber.toString().padLeft(2, '0')}');
    }

    if (parts.isEmpty) return const SizedBox.shrink();

    return Row(
      children: [
        for (int i = 0; i < parts.length; i++) ...[
          if (i > 0) ...[
            const SizedBox(width: 7),
            const Text(
              '·',
              style: TextStyle(
                color: AppColors.textTertiary,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(width: 7),
          ],
          Text(
            parts[i],
            style: TextStyle(
              color: (i == parts.length - 1 && parts.length > 1)
                  ? AppColors.celestialCyan
                  : AppColors.textTertiary,
              fontSize: 10.9,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ],
    );
  }

  Widget _fallbackImage() {
    return Container(
      color: AppColors.bgPrimary,
      child: const Center(
        child: Icon(Icons.movie_outlined,
            size: 64, color: AppColors.textSecondary),
      ),
    );
  }

  // ── Title ─────────────────────────────────────────────────────────────

  Widget _buildTitleSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Episode name
        Text(
          _item.name,
          style: const TextStyle(
            color: AppColors.textPrimary,
            fontSize: 19.6,
            fontWeight: FontWeight.bold,
            height: 1.2,
          ),
        ),
        // Series name (if different from title)
        if (_item.seriesName.isNotEmpty && _item.seriesName != _item.name)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              _item.seriesName,
              style: const TextStyle(
                color: AppColors.textWarmGray,
                fontSize: 14,
                fontWeight: FontWeight.w400,
              ),
            ),
          ),
      ],
    );
  }

  // ── Meta Chips ────────────────────────────────────────────────────────

  Widget _buildMetaChips() {
    final chips = <Widget>[];

    if (_item.productionYear > 0) {
      chips.add(MetaChip(
        label: '${_item.productionYear}',
        backgroundColor: AppColors.chipBg,
        border: const BorderSide(color: AppColors.borderSubtle, width: 0.5),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        textStyle: const TextStyle(color: AppColors.textPrimary, fontSize: 12, fontWeight: FontWeight.w500),
      ));
    }
    if (_item.communityRating > 0) {
      chips.add(MetaChip(
        label: _item.communityRating.toStringAsFixed(1),
        icon: Icons.star_rounded,
        iconColor: AppColors.playGold,
        backgroundColor: AppColors.chipBg,
        border: const BorderSide(color: AppColors.borderSubtle, width: 0.5),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        textStyle: const TextStyle(color: AppColors.textPrimary, fontSize: 12, fontWeight: FontWeight.w500),
      ));
    }
    if (_item.officialRating.isNotEmpty) {
      chips.add(MetaChip(
        label: _item.officialRating,
        backgroundColor: AppColors.chipBg,
        border: const BorderSide(color: AppColors.borderSubtle, width: 0.5),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        textStyle: const TextStyle(color: AppColors.textPrimary, fontSize: 12, fontWeight: FontWeight.w500),
      ));
    }
    if (_item.durationText.isNotEmpty) {
      chips.add(MetaChip(
        label: _item.durationText,
        backgroundColor: AppColors.chipBg,
        border: const BorderSide(color: AppColors.borderSubtle, width: 0.5),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        textStyle: const TextStyle(color: AppColors.textPrimary, fontSize: 12, fontWeight: FontWeight.w500),
      ));
    }

    if (chips.isEmpty) return const SizedBox.shrink();

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: chips,
    );
  }

  // ── Play Button (mobile) ──────────────────────────────────────────────

  Widget _buildPlayButton() {
    final progress = _item.userData?.progressPercent ?? 0;
    final playLabel = progress > 0 ? '继续播放' : '播放';

    return PillButton(
      icon: Icons.play_arrow_rounded,
      label: playLabel,
      backgroundColor: AppColors.auroraGreen,
      textColor: AppColors.textPrimary,
      onPressed: () {
        _launchPlayer();
      },
      onMenuPressed: () => _showMoreOptions(),
    );
  }

  // ── Series Info Card ──────────────────────────────────────────────────

  Widget _buildSeriesCard() {
    if (_item.seriesName.isEmpty) return const SizedBox.shrink();

    final token = ref.read(authProvider).authResult?.token;
    final seriesThumbUrl = _item.seriesId.isNotEmpty
        ? ApiClient.directImageUrl(
            _item.seriesId,
            serverUrl: _embyServerUrl,
            token: token,
            maxWidth: 160,
          )
        : ApiClient.posterImageUrl(
            _item,
            serverUrl: _embyServerUrl,
            token: token,
            maxWidth: 160,
          );

    return MouseRegion(
      cursor: _item.seriesId.isNotEmpty
          ? SystemMouseCursors.click
          : MouseCursor.defer,
      child: GestureDetector(
        onTap: _item.seriesId.isNotEmpty
            ? () {
                Navigator.of(context).push(
                  AetherPageRoute(
                    page: SeriesDetailScreen(
                      series: MediaItem(
                        id: _item.seriesId,
                        name: _item.seriesName,
                        type: 'Series',
                      ),
                    ),
                    type: AetherTransitionType.slideFromRight,
                  ),
                );
              }
            : null,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.cardBg,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            children: [
              // Series thumbnail
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: SizedBox(
                  width: 64,
                  height: 64,
                  child: seriesThumbUrl.isNotEmpty
                      ? Image.network(
                          seriesThumbUrl,
                          fit: BoxFit.cover,
                          headers: ApiClient.sanitizeImageHeaders(),
                          errorBuilder: (_, __, ___) => Container(
                            color: AppColors.chipBg,
                            child: const Icon(Icons.tv,
                                color: AppColors.textSecondary, size: 28),
                          ),
                        )
                      : Container(
                          color: AppColors.chipBg,
                          child: const Icon(Icons.tv,
                              color: AppColors.textSecondary, size: 28),
                        ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      '所属剧集',
                      style: TextStyle(
                        color: AppColors.textWarmGray,
                        fontSize: 11,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _item.seriesName,
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (_item.episodeLabel.isNotEmpty)
                      Text(
                        _item.episodeLabel,
                        style: const TextStyle(
                          color: AppColors.textWarmGray,
                          fontSize: 12,
                        ),
                      ),
                  ],
                ),
              ),
              if (_item.seriesId.isNotEmpty)
                const Icon(
                  Icons.chevron_right_rounded,
                  color: AppColors.textSecondary,
                  size: 22,
                ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Overview ──────────────────────────────────────────────────────────

  Widget _buildOverviewSection() {
    if (_item.overview.isEmpty) return const SizedBox.shrink();

    const maxChars = 200;
    final needsTruncation = _item.overview.length > maxChars;
    final displayText =
        needsTruncation && !_overviewExpanded
            ? '${_item.overview.substring(0, maxChars)}…'
            : _item.overview;

    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '简介',
            style: TextStyle(
              color: AppColors.textPrimary,
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            displayText,
            style: const TextStyle(
              color: AppColors.textWarmGray,
              fontSize: 11.9,
              height: 1.8,
            ),
          ),
          if (needsTruncation)
            GestureDetector(
              onTap: () =>
                  setState(() => _overviewExpanded = !_overviewExpanded),
              child: Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  _overviewExpanded ? '收起' : '展开全部',
                  style: const TextStyle(
                    color: AppColors.playGold,
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  // ── Cast & Crew ───────────────────────────────────────────────────────

  Widget _buildCastSection() {
    final actors = _item.actors;
    final directors = _item.directors;
    final writers = _item.writers;

    if (actors.isEmpty && directors.isEmpty && writers.isEmpty) {
      return const SizedBox.shrink();
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '演职人员',
            style: TextStyle(
              color: AppColors.textPrimary,
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 12),
          // Horizontal scrolling cast list
          SizedBox(
            height: 110,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: actors.length + directors.length + writers.length,
              separatorBuilder: (_, __) => const SizedBox(width: 12),
              itemBuilder: (context, index) {
                final person = _allPeople[index];
                return _CastCard(
                  person: person,
                  token:
                      ref.read(authProvider).authResult?.token,
                  embyServerUrl: _embyServerUrl,
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  List<Person> get _allPeople => [
        ..._item.directors,
        ..._item.writers,
        ..._item.actors,
      ];

  // ── Control Panel ─────────────────────────────────────────────────────

  Widget _buildControlPanel() {
    // 构建媒体源选项
    final sources = _streamInfo?.mediaSources ?? [];
    final sourceOptions = sources
        .map((s) => AetherDropdownOption(
              label: s.name.isNotEmpty ? s.name : '未知',
              subtitle: s.container.isNotEmpty ? s.container.toUpperCase() : null,
            ))
        .toList();

    // 构建音频选项
    final audioOptions = _audioStreams
        .map((s) => AetherDropdownOption(
              label: s.displayTitle.isNotEmpty ? s.displayTitle : s.language,
              subtitle: s.codec.isNotEmpty ? s.codec.toUpperCase() : null,
            ))
        .toList();

    // 构建字幕选项（含默认与关闭字幕，避免未选择时误高亮第一条字幕）
    final subtitleOptions = <AetherDropdownOption>[
      const AetherDropdownOption(label: '自动（默认）'),
      const AetherDropdownOption(label: '关闭字幕'),
      ..._subtitleStreams.map(
        (s) => AetherDropdownOption(
          label: s.displayTitle.isNotEmpty ? s.displayTitle : s.language,
        ),
      ),
    ];
    final subtitleDropdownIndex = _selectedSubtitleIndex == null
        ? 0
        : (_selectedSubtitleIndex! < 0
            ? 1
            : (_selectedSubtitleIndex! + 2)
                .clamp(0, subtitleOptions.length - 1));

    return Container(
      decoration: BoxDecoration(
        color: AppColors.nebulaDark,
        border: Border.all(color: AppColors.borderSubtle, width: 1),
        borderRadius: BorderRadius.circular(AppColors.radiusLg),
      ),
      padding: const EdgeInsets.all(22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── 媒体源 ──
          if (sourceOptions.isNotEmpty)
            AetherDropdown(
              label: '媒体源',
              options: sourceOptions,
              selectedIndex:
                  _selectedSourceIndex.clamp(0, sourceOptions.length - 1),
              onChanged: (i) => setState(() {
                _selectedSourceIndex = i;
                // 切换媒体源后重置音轨与字幕索引，避免沿用旧源的越界索引
                _selectedAudioIndex = null;
                _selectedSubtitleIndex = null;
              }),
            ),
          const SizedBox(height: 18),

          // ── 音频 ──
          if (audioOptions.isNotEmpty)
            AetherDropdown(
              label: '音频',
              options: audioOptions,
              selectedIndex:
                  (_selectedAudioIndex ?? 0).clamp(0, audioOptions.length - 1),
              onChanged: (i) => setState(() => _selectedAudioIndex = i),
            ),
          const SizedBox(height: 18),

          // ── 字幕 ──
          if (_subtitleStreams.isNotEmpty)
            AetherDropdown(
              label: '字幕',
              options: subtitleOptions,
              selectedIndex: subtitleDropdownIndex,
              onChanged: (i) => setState(() {
                if (i == 0) {
                  _selectedSubtitleIndex = null;
                } else if (i == 1) {
                  _selectedSubtitleIndex = -1;
                } else {
                  _selectedSubtitleIndex = i - 2;
                }
              }),
            ),
          const SizedBox(height: 22),

          // ── 播放按钮（渐变色） ──
          SizedBox(
            width: double.infinity,
            height: 48,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [AppColors.celestialCyan, AppColors.novaPurple],
                ),
                borderRadius: BorderRadius.circular(AppColors.radiusMd),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.celestialCyan.withValues(alpha: 0.3),
                    blurRadius: 20,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(AppColors.radiusMd),
                  onTap: () {
                    _launchPlayer();
                  },
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.play_arrow_rounded, color: AppColors.deepVoid, size: 22),
                      SizedBox(width: 8),
                      Text(
                        '播放',
                        style: TextStyle(
                          color: AppColors.deepVoid,
                          fontSize: 12.9,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── User Progress ─────────────────────────────────────────────────────

  Widget _buildUserProgressSection() {
    final userData = _item.userData;
    if (userData == null || userData.playCount == 0) {
      return const SizedBox.shrink();
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.cardBg,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            Icon(
              userData.played
                  ? Icons.check_circle_rounded
                  : Icons.play_circle_rounded,
              size: 24,
              color: userData.played
                  ? AppColors.auroraGreen
                  : AppColors.playGold,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    userData.played ? '已观看' : '已观看 ${userData.playCount} 次',
                    style: const TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 14,
                    ),
                  ),
                  if (userData.progressPercent > 0) ...[
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(2),
                      child: LinearProgressIndicator(
                        value: userData.progressPercent,
                        backgroundColor: AppColors.chipBg,
                        color: AppColors.playGold,
                        minHeight: 4,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${(userData.progressPercent * 100).toStringAsFixed(0)}%',
                      style: const TextStyle(
                        color: AppColors.textWarmGray,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── More options sheet ────────────────────────────────────────────────

  void _showMoreOptions() {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.bgPrimary,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 12),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.borderSubtle,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 16),
              _BottomSheetItem(
                icon: Icons.info_outline_rounded,
                label: '媒体详情',
                onTap: () {
                  Navigator.pop(context);
                  _showMediaDetailDialog();
                },
              ),
              _BottomSheetItem(
                icon: Icons.share_rounded,
                label: '复制标题分享',
                onTap: () async {
                  final messenger = ScaffoldMessenger.maybeOf(this.context);
                  Navigator.pop(context);
                  await Clipboard.setData(
                    ClipboardData(text: _item.displayTitle),
                  );
                  messenger?.showSnackBar(
                    const SnackBar(
                      content: Text('已复制标题到剪贴板'),
                      duration: Duration(seconds: 2),
                    ),
                  );
                },
              ),
              _BottomSheetItem(
                icon: (_item.userData?.isFavorite ?? false)
                    ? Icons.favorite_rounded
                    : Icons.favorite_border_rounded,
                label: (_item.userData?.isFavorite ?? false)
                    ? '取消收藏'
                    : '添加到收藏',
                onTap: () async {
                  final messenger = ScaffoldMessenger.maybeOf(this.context);
                  Navigator.pop(context);
                  final auth = ref.read(authProvider).authResult;
                  if (auth == null || _embyServerUrl.isEmpty) return;
                  final currentFav = _item.userData?.isFavorite ?? false;
                  try {
                    final nextFav =
                        await ref.read(apiClientProvider).toggleFavorite(
                              serverUrl: _embyServerUrl,
                              token: auth.token,
                              userId: auth.user.id,
                              itemId: _item.id,
                              isFavorite: currentFav,
                            );
                    if (mounted) _loadData();
                    messenger?.showSnackBar(
                      SnackBar(
                        content: Text(nextFav ? '已添加到收藏' : '已取消收藏'),
                        duration: const Duration(seconds: 2),
                      ),
                    );
                  } catch (e) {
                    messenger?.showSnackBar(
                      SnackBar(
                        content: Text('操作失败：$e'),
                        duration: const Duration(seconds: 2),
                      ),
                    );
                  }
                },
              ),
              const SizedBox(height: 12),
            ],
          ),
        );
      },
    );
  }

  void _showMediaDetailDialog() {
    final providerIds = _item.providerIds;

    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          backgroundColor: AppColors.bgPrimary,
          title: const Text(
            '媒体详情',
            style: TextStyle(color: AppColors.textPrimary),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _detailRow('ID', _item.id),
                _detailRow('类型', _item.type),
                if (_item.productionYear > 0)
                  _detailRow('年份', '${_item.productionYear}'),
                if (_item.runTimeTicks > 0)
                  _detailRow('时长', _item.durationFormatted),
                if (providerIds.containsKey('Imdb'))
                  _detailRow('IMDB', providerIds['Imdb']!),
                if (providerIds.containsKey('Tmdb'))
                  _detailRow('TMDB', providerIds['Tmdb']!),
                if (providerIds.containsKey('Tvdb'))
                  _detailRow('TVDB', providerIds['Tvdb']!),
                if (_primarySource != null) ...[
                  const Divider(color: AppColors.borderSubtle),
                  _detailRow('容器', _primarySource!.container.toUpperCase()),
                  if (_primarySource!.size > 0)
                    _detailRow('文件大小', _formatSize(_primarySource!.size)),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('关闭',
                  style: TextStyle(color: AppColors.playGold)),
            ),
          ],
        );
      },
    );
  }

  Widget _detailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 64,
            child: Text(
              label,
              style: const TextStyle(
                color: AppColors.textWarmGray,
                fontSize: 12,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontSize: 12,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// Private helper widgets
// ═══════════════════════════════════════════════════════════════════════════

/// Hover‑aware play button that shows a 60px circle on hover.
class _HoverPlayButton extends StatefulWidget {
  final VoidCallback onPressed;

  const _HoverPlayButton({required this.onPressed});

  @override
  State<_HoverPlayButton> createState() => _HoverPlayButtonState();
}

class _HoverPlayButtonState extends State<_HoverPlayButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: widget.onPressed,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          width: 60,
          height: 60,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: _hovered ? AppColors.accentGradient : null,
            color: _hovered ? null : AppColors.celestialCyan.withValues(alpha: 0.3),
            boxShadow: _hovered
                ? [
                    BoxShadow(
                      color: AppColors.celestialCyan.withValues(alpha: 0.4),
                      blurRadius: 24,
                      spreadRadius: 4,
                    ),
                  ]
                : [],
          ),
          child: Icon(
            Icons.play_arrow_rounded,
            size: 32,
            color: _hovered ? AppColors.deepVoid : Colors.white,
          ),
        ),
      ),
    );
  }
}

/// Small meta chip (year, rating, duration, etc.)


/// Cast / crew avatar card for horizontal scrolling list
class _CastCard extends StatelessWidget {
  final Person person;
  final String? token;
  final String embyServerUrl;

  const _CastCard({
    required this.person,
    this.token,
    required this.embyServerUrl,
  });

  @override
  Widget build(BuildContext context) {
    // Person.id 可空：为空时不能出图，否则地址里会拼出 "null" 而必然 404
    final personId = person.id;
    final imageUrl = (personId != null && person.hasImage)
        ? ApiClient.imageProxyUrl(personId, maxWidth: 120)
        : null;

    return SizedBox(
      width: 72,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Avatar
          ClipOval(
            child: SizedBox(
              width: 56,
              height: 56,
              child: imageUrl != null
                  ? Image.network(
                      imageUrl,
                      fit: BoxFit.cover,
                      headers: ApiClient.sanitizeImageHeaders(),
                      errorBuilder: (_, __, ___) => Container(
                        color: AppColors.chipBg,
                        child: const Icon(Icons.person,
                            color: AppColors.textSecondary, size: 28),
                      ),
                    )
                  : Container(
                      color: AppColors.chipBg,
                      child: const Icon(Icons.person,
                          color: AppColors.textSecondary, size: 28),
                    ),
            ),
          ),
          const SizedBox(height: 6),
          // Name
          Text(
            person.name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: AppColors.textPrimary,
              fontSize: 10,
              fontWeight: FontWeight.w500,
              height: 1.2,
            ),
          ),
          // Role
          if (person.role != null && person.role!.isNotEmpty)
            Text(
              person.role!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppColors.textWarmGray,
                fontSize: 9,
              ),
            ),
          // Type badge
          Text(
            person.type,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: AppColors.textWarmGray,
              fontSize: 9,
            ),
          ),
        ],
      ),
    );
  }
}

/// Bottom sheet menu item
class _BottomSheetItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  const _BottomSheetItem({
    required this.icon,
    required this.label,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(icon, color: AppColors.textPrimary, size: 22),
      title: Text(
        label,
        style: const TextStyle(
          color: AppColors.textPrimary,
          fontSize: 15,
        ),
      ),
      onTap: onTap,
    );
  }
}
