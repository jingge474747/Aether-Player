import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../screens/player_page.dart';
import '../screens/series_detail_screen.dart';
import '../models/media_models.dart';
import '../providers/auth_provider.dart';
import '../services/api_client.dart';
import '../theme/app_colors.dart';
import '../utils/episode_utils.dart';
import '../widgets/aether_page_route.dart';
import '../widgets/meta_chip.dart';

class MediaDetailScreen extends ConsumerStatefulWidget {
  final MediaItem item;

  const MediaDetailScreen({super.key, required this.item});

  @override
  ConsumerState<MediaDetailScreen> createState() => _MediaDetailScreenState();
}

class _MediaDetailScreenState extends ConsumerState<MediaDetailScreen> {
  MediaItem? _detailItem;
  MediaStreamInfo? _streamInfo;
  int _selectedSourceIndex = 0;
  List<MediaItem> _seasons = [];
  List<MergedEpisode> _episodes = [];
  String? _selectedSeasonId;
  bool _loadingStream = false;
  bool _loadingSeasons = false;
  bool _loadingEpisodes = false;

  String? _serverUrl;

  MediaItem get _item => _detailItem ?? widget.item;

  MediaSource? get _selectedSource {
    final sources = _streamInfo?.mediaSources;
    if (sources == null || sources.isEmpty) return null;
    return sources[_selectedSourceIndex.clamp(0, sources.length - 1)];
  }

  @override
  void initState() {
    super.initState();
    _loadServerUrl();
    _loadItemDetail();
    _loadPlaybackInfo();
    if (widget.item.isSeries) {
      _loadSeasons();
    }
  }

  Future<void> _loadServerUrl() async {
    final auth = ref.read(authProvider).authResult;
    final url = (auth?.serverUrl.isNotEmpty == true)
        ? auth!.serverUrl
        : await ref.read(storageServiceProvider).getServerUrl();
    if (mounted) setState(() => _serverUrl = url ?? ApiClient.activeServerUrl);
  }

  Future<void> _loadItemDetail() async {
    final auth = ref.read(authProvider).authResult;
    final token = auth?.token;
    final serverUrl = (auth?.serverUrl.isNotEmpty == true)
        ? auth!.serverUrl
        : await ref.read(storageServiceProvider).getServerUrl();
    if (token == null || serverUrl == null || serverUrl.isEmpty) return;

    try {
      final detail = await ref.read(apiClientProvider).getItemDetail(
            serverUrl: serverUrl,
            token: token,
            userId: auth?.user.id ?? '',
            itemId: widget.item.id,
          );
      if (mounted) setState(() => _detailItem = detail);
    } catch (_) {}
  }

  Future<void> _loadPlaybackInfo() async {
    final token = ref.read(authProvider).authResult?.token;
    final serverUrl = await ref.read(storageServiceProvider).getServerUrl();
    if (token == null || serverUrl == null) return;

    setState(() => _loadingStream = true);
    try {
      final userId = ref.read(authProvider).authResult?.user.id ?? '';
      final info = await ref.read(apiClientProvider).getPlaybackInfo(
            serverUrl: serverUrl,
            token: token,
            userId: userId,
            itemId: widget.item.id,
          );
      if (mounted) setState(() => _streamInfo = info);
    } catch (_) {}
    finally {
      if (mounted) setState(() => _loadingStream = false);
    }
  }

  Future<void> _loadSeasons() async {
    final token = ref.read(authProvider).authResult?.token;
    final serverUrl = await ref.read(storageServiceProvider).getServerUrl();
    if (token == null || serverUrl == null) return;

    setState(() => _loadingSeasons = true);
    try {
      final userId = ref.read(authProvider).authResult?.user.id ?? '';
      final result = await ref.read(apiClientProvider).getSeasons(
            serverUrl: serverUrl,
            token: token,
            userId: userId,
            seriesId: widget.item.id,
          );
      if (mounted) {
        setState(() {
          _seasons = result.items;
          _loadingSeasons = false;
        });
        if (_seasons.isNotEmpty) {
          final preferred = _seasons.firstWhere(
            (s) => s.indexNumber > 0,
            orElse: () => _seasons.first,
          );
          _loadEpisodes(preferred.id);
        }
      }
    } catch (_) {
      if (mounted) setState(() => _loadingSeasons = false);
    }
  }

  Future<void> _loadEpisodes(String seasonId) async {
    final token = ref.read(authProvider).authResult?.token;
    final serverUrl = await ref.read(storageServiceProvider).getServerUrl();
    if (token == null || serverUrl == null) return;

    setState(() {
      _loadingEpisodes = true;
      _selectedSeasonId = seasonId;
    });
    try {
      final userId = ref.read(authProvider).authResult?.user.id ?? '';
      final result = await ref.read(apiClientProvider).getEpisodes(
            serverUrl: serverUrl,
            token: token,
            userId: userId,
            seriesId: widget.item.id,
            seasonId: seasonId,
          );
      if (mounted) {
        final merged = mergeEpisodes(result.items);
        setState(() {
          _episodes = merged;
          _loadingEpisodes = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loadingEpisodes = false);
    }
  }

  // ── Version merging ──────────────────────────────────────────────



  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final item = _item;
    final auth = ref.watch(authProvider).authResult;
    final token = auth?.token;
    final serverUrl = (auth?.serverUrl.isNotEmpty == true)
        ? auth!.serverUrl
        : (_serverUrl ?? ApiClient.activeServerUrl);
    final headerImgUrl = ApiClient.heroImageUrl(
      item,
      serverUrl: serverUrl,
      token: token,
      maxWidth: 960,
    );

    return Scaffold(
      body: CustomScrollView(
        slivers: [
          // Hero image
          SliverAppBar(
            expandedHeight: 300,
            pinned: true,
            flexibleSpace: FlexibleSpaceBar(
              background: Stack(
                fit: StackFit.expand,
                children: [
                  if (headerImgUrl.isNotEmpty)
                    Image.network(
                      headerImgUrl,
                      fit: BoxFit.cover,
                      headers: ApiClient.sanitizeImageHeaders(),
                      errorBuilder: (_, __, ___) => _buildHeaderFallback(theme),
                    )
                  else
                    _buildHeaderFallback(theme),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Colors.transparent, Colors.black87],
                        stops: [0.4, 1.0],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Content
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Title
                  Text(
                    item.name,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Meta row
                  Wrap(
                    spacing: 12,
                    runSpacing: 8,
                    children: [
                      if (item.productionYear > 0) MetaChip(label: '${item.productionYear}'),
                      if (item.communityRating > 0)
                        MetaChip(
                          label: item.communityRating.toStringAsFixed(1),
                          icon: Icons.star_rounded,
                          iconColor: AppColors.supernova,
                        ),
                      if (item.officialRating.isNotEmpty) MetaChip(label: item.officialRating),
                      if (item.durationText.isNotEmpty) MetaChip(label: item.durationText),
                      if (item.type.isNotEmpty) MetaChip(label: _typeLabel(item.type)),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // Genres
                  if (item.genres.isNotEmpty) ...[
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: item.genres
                          .map((g) => Chip(
                                label: Text(g, style: theme.textTheme.bodySmall),
                                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                visualDensity: VisualDensity.compact,
                                padding: EdgeInsets.zero,
                              ))
                          .toList(),
                    ),
                  const SizedBox(height: 16),
                ],

                // 播放源选择器（同一影片存在多个版本/源时展示）
                if (_streamInfo != null && _streamInfo!.mediaSources.length > 1) ...[
                  Text(
                    '播放源',
                    style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: List.generate(_streamInfo!.mediaSources.length, (i) {
                      final source = _streamInfo!.mediaSources[i];
                      final isSelected = i == _selectedSourceIndex;
                      final label = source.name.isNotEmpty
                          ? source.name
                          : (source.container.isNotEmpty
                              ? '源 ${i + 1} (${source.container.toUpperCase()})'
                              : '源 ${i + 1}');
                      return ChoiceChip(
                        label: Text(
                          label,
                          overflow: TextOverflow.ellipsis,
                        ),
                        selected: isSelected,
                        selectedColor: AppColors.celestialCyan.withValues(alpha: 0.2),
                        labelStyle: TextStyle(
                          color: isSelected
                              ? AppColors.celestialCyan
                              : AppColors.textSecondary,
                          fontSize: 12,
                          fontWeight:
                              isSelected ? FontWeight.w600 : FontWeight.normal,
                        ),
                        side: BorderSide(
                          color: isSelected
                              ? AppColors.celestialCyan
                              : AppColors.borderSubtle,
                        ),
                        onSelected: (_) =>
                            setState(() => _selectedSourceIndex = i),
                      );
                    }),
                  ),
                  const SizedBox(height: 16),
                ],

                // Play button
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          icon: const Icon(Icons.play_arrow_rounded),
                          label: Text(
                            (item.userData?.progressPercent ?? 0) > 0 ? '继续播放' : '播放',
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.celestialCyan,
                            foregroundColor: AppColors.deepVoid,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onPressed: () async {
                            final ud = item.userData;
                            final startAtMs =
                                (ud != null && ud.playbackPositionTicks > 0 && !ud.played)
                                    ? ud.playbackPositionTicks ~/ 10000
                                    : 0;
                            await Navigator.of(context, rootNavigator: true).push(MaterialPageRoute(
                              builder: (_) => PlayerPage(
                                itemId: item.id,
                                title: item.displayTitle,
                                startAtMs: startAtMs,
                                mediaSourceId: _selectedSource?.id,
                                // 电影等非剧集类型这两个字段为空，会传 null
                                seriesId: item.seriesId.isNotEmpty ? item.seriesId : null,
                                seasonId: item.seasonId.isNotEmpty ? item.seasonId : null,
                                item: item,
                              ),
                            ));
                            if (mounted) {
                              _loadItemDetail();
                              if (_selectedSeasonId != null) {
                                _loadEpisodes(_selectedSeasonId!);
                              }
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: 12),
                      IconButton.outlined(
                        tooltip: (item.userData?.isFavorite ?? false)
                            ? '取消收藏'
                            : '加入收藏',
                        icon: Icon(
                          (item.userData?.isFavorite ?? false)
                              ? Icons.favorite_rounded
                              : Icons.favorite_border_rounded,
                          color: (item.userData?.isFavorite ?? false)
                              ? AppColors.plasmaPink
                              : AppColors.textSecondary,
                        ),
                        style: IconButton.styleFrom(
                          padding: const EdgeInsets.all(13),
                          side: const BorderSide(color: AppColors.borderSubtle),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onPressed: () async {
                          final currentAuth = ref.read(authProvider).authResult;
                          if (currentAuth == null || serverUrl.isEmpty) return;
                          final messenger = ScaffoldMessenger.maybeOf(context);
                          final currentFav = item.userData?.isFavorite ?? false;
                          try {
                            final nextFav = await ref
                                .read(apiClientProvider)
                                .toggleFavorite(
                                  serverUrl: serverUrl,
                                  token: currentAuth.token,
                                  userId: currentAuth.user.id,
                                  itemId: item.id,
                                  isFavorite: currentFav,
                                );
                            if (mounted) _loadItemDetail();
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
                    ],
                  ),
                ),

                // Overview
                  if (item.overview.isNotEmpty) ...[
                    Text(
                      '简介',
                      style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      item.overview,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: AppColors.textSecondary,
                        height: 1.6,
                      ),
                    ),
                    const SizedBox(height: 24),
                  ],

                  // Seasons (for Series)
                  if (item.isSeries) ...[
                    Text(
                      '剧集',
                      style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 12),
                    if (_loadingSeasons)
                      const Center(child: CircularProgressIndicator())
                    else if (_seasons.isNotEmpty) ...[
                      // Season selector
                      SizedBox(
                        height: 40,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: _seasons.length,
                          separatorBuilder: (_, __) => const SizedBox(width: 8),
                          itemBuilder: (context, index) {
                            final season = _seasons[index];
                            final isSelected = season.id == _selectedSeasonId;
                            return FilterChip(
                              label: Text(season.name),
                              selected: isSelected,
                              onSelected: (_) => _loadEpisodes(season.id),
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: 16),
                      // Episodes list
                      if (_loadingEpisodes)
                        const Center(child: CircularProgressIndicator())
                      else
                        ..._episodes.map((merged) => _EpisodeTile(
                              merged: merged,
                              serverUrl: serverUrl,
                              token: token,
                            )),
                    ],
                    const SizedBox(height: 24),
                  ],

                  // Media streams
                  if (_loadingStream)
                    const Center(
                      child: Padding(
                        padding: EdgeInsets.all(16),
                        child: CircularProgressIndicator(),
                      ),
                    )
                  else if (_streamInfo != null) ...[
                    // Video info
                    if (_videoStreams.isNotEmpty) ...[
                      _StreamSection(title: '视频', streams: _videoStreams),
                      const SizedBox(height: 16),
                    ],
                    // Audio info
                    if (_audioStreams.isNotEmpty) ...[
                      _StreamSection(title: '音频', streams: _audioStreams),
                      const SizedBox(height: 16),
                    ],
                    // Subtitle info
                    if (_subtitleStreams.isNotEmpty) ...[
                      _StreamSection(title: '字幕', streams: _subtitleStreams),
                      const SizedBox(height: 16),
                    ],
                    // Container info
                    if (_selectedSource != null) ...[
                      _StreamSection(
                        title: '源信息',
                        streams: [],
                        container: _selectedSource!.container,
                        bitrate: _selectedSource!.bitrate,
                        size: _selectedSource!.size,
                      ),
                    ],
                  ],

                  // Series info (for episodes)
                  if (item.seriesName.isNotEmpty && !item.isSeries) ...[
                    const SizedBox(height: 16),
                    Card(
                      child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: item.seriesId.isNotEmpty
                            ? () {
                                Navigator.of(context).push(
                                  AetherPageRoute(
                                    page: SeriesDetailScreen(
                                      series: MediaItem(
                                        id: item.seriesId,
                                        name: item.seriesName,
                                        type: 'Series',
                                      ),
                                    ),
                                    type: AetherTransitionType.slideFromRight,
                                  ),
                                );
                              }
                            : null,
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Row(
                            children: [
                              const Icon(Icons.tv, size: 20),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(item.seriesName, style: theme.textTheme.titleSmall),
                                    if (item.episodeLabel.isNotEmpty)
                                      Text(
                                        item.episodeLabel,
                                        style: theme.textTheme.bodySmall?.copyWith(
                                          color: AppColors.textTertiary,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              if (item.seriesId.isNotEmpty)
                                const Icon(
                                  Icons.chevron_right_rounded,
                                  color: AppColors.textSecondary,
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],

                  // User data (playback progress)
                  if (item.userData != null && item.userData!.playCount > 0) ...[
                    const SizedBox(height: 16),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Row(
                          children: [
                            Icon(
                              item.userData!.played ? Icons.check_circle : Icons.play_circle,
                              size: 20,
                              color: item.userData!.played
                                  ? AppColors.auroraGreen
                                  : AppColors.celestialCyan,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    item.userData!.played ? '已观看' : '已观看 ${item.userData!.playCount} 次',
                                    style: theme.textTheme.bodyMedium,
                                  ),
                                  if (item.userData!.progressPercent > 0)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 4),
                                      child: LinearProgressIndicator(
                                        value: item.userData!.progressPercent,
                                        backgroundColor: AppColors.stardust,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<MediaStream> get _videoStreams =>
      _selectedSource?.mediaStreams.where((s) => s.isVideo).toList() ?? [];

  List<MediaStream> get _audioStreams =>
      _selectedSource?.mediaStreams.where((s) => s.isAudio).toList() ?? [];

  List<MediaStream> get _subtitleStreams =>
      _selectedSource?.mediaStreams.where((s) => s.isSubtitle).toList() ?? [];

  Widget _buildHeaderFallback(ThemeData theme) {
    return Container(
      color: AppColors.stardust,
      child: Center(
        child: Icon(Icons.movie_outlined, size: 64, color: AppColors.textTertiary),
      ),
    );
  }

  String _typeLabel(String type) {
    switch (type) {
      case 'Movie': return '电影';
      case 'Series': return '剧集';
      case 'Episode': return '剧集';
      case 'Audio': return '音乐';
      default: return type;
    }
  }
}

class _EpisodeTile extends StatefulWidget {
  final MergedEpisode merged;
  final String serverUrl;
  final String? token;

  const _EpisodeTile({
    required this.merged,
    required this.serverUrl,
    this.token,
  });

  @override
  State<_EpisodeTile> createState() => _EpisodeTileState();
}

class _EpisodeTileState extends State<_EpisodeTile> {
  bool _showVersions = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final merged = widget.merged;
    final episode = merged.primary;
    final imageUrl = ApiClient.imageProxyUrl(merged.selectedVersion.id, maxWidth: 200);

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Column(
        children: [
          ListTile(
            onTap: () {
              final startAtMs = episode.userData != null &&
                      episode.userData!.playbackPositionTicks > 0
                  ? episode.userData!.playbackPositionTicks ~/ 10000
                  : 0;
              Navigator.of(context, rootNavigator: true).push(MaterialPageRoute(
                builder: (_) => PlayerPage(
                  itemId: merged.selectedVersion.id,
                  title: '${episode.episodeLabel} ${episode.name}',
                  startAtMs: startAtMs,
                  // 自动播放下一集所需；为空时传 null 以跳过无意义的剧集查询
                  seriesId: episode.seriesId.isNotEmpty ? episode.seriesId : null,
                  seasonId: episode.seasonId.isNotEmpty ? episode.seasonId : null,
                  item: episode,
                ),
              ));
            },
            leading: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: SizedBox(
                width: 80,
                height: 45,
                child: episode.hasPrimaryImage
                    ? Image.network(
                        imageUrl,
                        fit: BoxFit.cover,
                        headers: ApiClient.sanitizeImageHeaders(),
                        errorBuilder: (_, __, ___) => Container(
                          color: AppColors.stardust,
                          child: const Center(child: Icon(Icons.play_circle_outline, size: 20)),
                        ),
                      )
                    : Container(
                        color: AppColors.stardust,
                        child: const Center(child: Icon(Icons.play_circle_outline, size: 20)),
                      ),
              ),
            ),
            title: Text(
              '${episode.episodeLabel} ${episode.name}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w500),
            ),
            subtitle: episode.overview.isNotEmpty
                ? Text(
                    episode.overview,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppColors.textTertiary,
                    ),
                  )
                : null,
            trailing: merged.hasMultipleVersions
                ? GestureDetector(
                    onTap: () => setState(() => _showVersions = !_showVersions),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: AppColors.accentSoft,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.layers_outlined, size: 12, color: AppColors.celestialCyan),
                          const SizedBox(width: 4),
                          Text(
                            '${merged.versions.length}版本',
                            style: TextStyle(
                              color: AppColors.celestialCyan,
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          Icon(
                            _showVersions ? Icons.expand_less : Icons.expand_more,
                            size: 14,
                            color: AppColors.celestialCyan,
                          ),
                        ],
                      ),
                    ),
                  )
                : (episode.durationText.isNotEmpty
                    ? Text(
                        episode.durationText,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppColors.textTertiary,
                        ),
                      )
                    : null),
          ),
          // Version selector dropdown
          if (_showVersions && merged.hasMultipleVersions)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: AppColors.stardust,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppColors.accentMedium),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '选择版本',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.textTertiary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: List.generate(merged.versions.length, (i) {
                        final v = merged.versions[i];
                        final isSelected = i == merged.selectedVersionIndex;
                        return GestureDetector(
                          onTap: () {
                            setState(() {
                              merged.selectedVersionIndex = i;
                              _showVersions = false;
                            });
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? AppColors.accentSoft
                                  : AppColors.stardust,
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(
                                color: isSelected
                                    ? AppColors.celestialCyan
                                    : AppColors.borderSubtle,
                              ),
                            ),
                            child: Text(
                              v.name.isNotEmpty ? v.name : '版本 ${i + 1}',
                              style: TextStyle(
                                color: isSelected ? AppColors.celestialCyan : AppColors.textSecondary,
                                fontSize: 12,
                                fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
                              ),
                            ),
                          ),
                        );
                      }),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}



class _StreamSection extends StatelessWidget {
  final String title;
  final List<MediaStream> streams;
  final String? container;
  final int? bitrate;
  final int? size;

  const _StreamSection({
    required this.title,
    required this.streams,
    this.container,
    this.bitrate,
    this.size,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        ...streams.map((s) => Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                children: [
                  if (s.displayTitle.isNotEmpty)
                    Expanded(
                      child: Text(
                        s.displayTitle,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                    )
                  else ...[
                    if (s.codec.isNotEmpty)
                      Text(
                        s.codec.toUpperCase(),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                    if (s.resolution.isNotEmpty) ...[
                      const SizedBox(width: 8),
                      Text(
                        s.resolution,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppColors.textTertiary,
                        ),
                      ),
                    ],
                    if (s.language.isNotEmpty) ...[
                      const SizedBox(width: 8),
                      Text(
                        s.language,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppColors.textTertiary,
                        ),
                      ),
                    ],
                  ],
                ],
              ),
            )),
        if (container != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Wrap(
              spacing: 12,
              children: [
                if (container!.isNotEmpty)
                  Text(
                    container!.toUpperCase(),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                if (bitrate != null && bitrate! > 0)
                  Text(
                    '${(bitrate! / 1000000).toStringAsFixed(1)} Mbps',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppColors.textTertiary,
                    ),
                  ),
                if (size != null && size! > 0)
                  Text(
                    _formatSize(size!),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppColors.textTertiary,
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  String _formatSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    if (bytes < 1024 * 1024 * 1024) return '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';
    return '${(bytes / 1024 / 1024 / 1024).toStringAsFixed(2)} GB';
  }
}
