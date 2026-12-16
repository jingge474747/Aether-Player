class MediaItem {
  final String id;
  final String name;
  final String type;
  final String overview;
  final double communityRating;
  final String officialRating;
  final List<String> genres;
  final int productionYear;
  final int runTimeTicks;
  final String dateCreated;
  final String? primaryImageTag;
  final String? backdropImageTag;
  final String? thumbImageTag;
  final String parentBackdropItemId;
  final String? parentBackdropImageTag;
  final String? seriesPrimaryImageTag;
  final String albumId;
  final String? albumPrimaryImageTag;
  final String seriesName;
  final int indexNumber;
  final int parentIndexNumber;
  final String seriesId;
  final String seasonId;
  final UserData? userData;
  final List<Person> people;
  final Map<String, String> providerIds;
  final int? childCount;        // 剧集的季数
  final String? status;         // Series状态: Continuing, Ended
  final String? officialRatingForSort; // 用于排序的评级

  MediaItem({
    required this.id,
    required this.name,
    required this.type,
    this.overview = '',
    this.communityRating = 0,
    this.officialRating = '',
    this.genres = const [],
    this.productionYear = 0,
    this.runTimeTicks = 0,
    this.dateCreated = '',
    this.primaryImageTag,
    this.backdropImageTag,
    this.thumbImageTag,
    this.parentBackdropItemId = '',
    this.parentBackdropImageTag,
    this.seriesPrimaryImageTag,
    this.albumId = '',
    this.albumPrimaryImageTag,
    this.seriesName = '',
    this.indexNumber = 0,
    this.parentIndexNumber = 0,
    this.seriesId = '',
    this.seasonId = '',
    this.userData,
    this.people = const [],
    this.providerIds = const {},
    this.childCount,
    this.status,
    this.officialRatingForSort,
  });

  factory MediaItem.fromJson(Map<String, dynamic> json) {
    String? primaryTag;
    String? backdropTag;
    String? thumbTag;
    String? parentBackdropTag;

    final imageTags = json['ImageTags'];
    if (imageTags is Map<String, dynamic>) {
      primaryTag = imageTags['Primary'] as String?;
      thumbTag = imageTags['Thumb'] as String?;
    }

    final backdropTags = json['BackdropImageTags'];
    if (backdropTags is List && backdropTags.isNotEmpty) {
      backdropTag = backdropTags[0] as String?;
    }

    final parentBackdropTags = json['ParentBackdropImageTags'];
    if (parentBackdropTags is List && parentBackdropTags.isNotEmpty) {
      parentBackdropTag = parentBackdropTags[0] as String?;
    }

    return MediaItem(
      id: json['Id'] as String? ?? '',
      name: json['Name'] as String? ?? '',
      type: json['Type'] as String? ?? '',
      overview: json['Overview'] as String? ?? '',
      communityRating: (json['CommunityRating'] as num?)?.toDouble() ?? 0,
      officialRating: json['OfficialRating'] as String? ?? '',
      genres: (json['Genres'] as List<dynamic>?)?.cast<String>() ?? [],
      productionYear: json['ProductionYear'] as int? ?? 0,
      runTimeTicks: json['RunTimeTicks'] as int? ?? 0,
      dateCreated: json['DateCreated'] as String? ?? '',
      primaryImageTag: primaryTag,
      backdropImageTag: backdropTag,
      thumbImageTag: thumbTag,
      parentBackdropItemId: json['ParentBackdropItemId'] as String? ?? '',
      parentBackdropImageTag: parentBackdropTag,
      seriesPrimaryImageTag: json['SeriesPrimaryImageTag'] as String?,
      albumId: json['AlbumId'] as String? ?? '',
      albumPrimaryImageTag: json['AlbumPrimaryImageTag'] as String?,
      seriesName: json['SeriesName'] as String? ?? '',
      indexNumber: json['IndexNumber'] as int? ?? 0,
      parentIndexNumber: json['ParentIndexNumber'] as int? ?? 0,
      seriesId: json['SeriesId'] as String? ?? '',
      seasonId: json['SeasonId'] as String? ?? '',
      userData: json['UserData'] != null ? UserData.fromJson(json['UserData'] as Map<String, dynamic>) : null,
      people: (json['People'] as List<dynamic>?)
              ?.map((e) => Person.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
      providerIds: (json['ProviderIds'] as Map<String, dynamic>?)
              ?.map((k, v) => MapEntry(k, v?.toString() ?? '')) ??
          {},
      childCount: json['ChildCount'] as int?,
      status: json['Status'] as String?,
      officialRatingForSort: json['OfficialRatingForSortName'] as String?,
    );
  }

  String get durationText {
    if (runTimeTicks == 0) return '';
    final minutes = (runTimeTicks / 10000000 / 60).round();
    if (minutes < 60) return '${minutes}m';
    final hours = minutes ~/ 60;
    final mins = minutes % 60;
    return '${hours}h ${mins}m';
  }

  bool get hasPrimaryImage => primaryImageTag != null && primaryImageTag!.isNotEmpty;
  bool get hasBackdrop => backdropImageTag != null && backdropImageTag!.isNotEmpty;
  bool get hasThumbImage => thumbImageTag != null && thumbImageTag!.isNotEmpty;
  bool get hasParentBackdrop =>
      parentBackdropItemId.isNotEmpty &&
      parentBackdropImageTag != null &&
      parentBackdropImageTag!.isNotEmpty;
  bool get hasSeriesPrimary =>
      seriesId.isNotEmpty &&
      seriesPrimaryImageTag != null &&
      seriesPrimaryImageTag!.isNotEmpty;
  bool get hasAlbumPrimary =>
      albumId.isNotEmpty &&
      albumPrimaryImageTag != null &&
      albumPrimaryImageTag!.isNotEmpty;

  /// 海报卡片优先选取的图片目标（含剧集父级封面、缩略图、专辑封面兜底）
  ({String itemId, String type})? get preferredPosterTarget {
    if (hasPrimaryImage) return (itemId: id, type: 'Primary');
    if (hasThumbImage) return (itemId: id, type: 'Thumb');
    if (hasSeriesPrimary) return (itemId: seriesId, type: 'Primary');
    if (hasAlbumPrimary) return (itemId: albumId, type: 'Primary');
    if (hasParentBackdrop) return (itemId: parentBackdropItemId, type: 'Backdrop');
    if (hasBackdrop) return (itemId: id, type: 'Backdrop');
    return null;
  }

  /// 横幅 / Hero 优先选取的宽屏图片目标（单集自动回退到所属剧集 Backdrop）
  ({String itemId, String type})? get preferredBackdropTarget {
    if (hasBackdrop) return (itemId: id, type: 'Backdrop');
    if (hasParentBackdrop) return (itemId: parentBackdropItemId, type: 'Backdrop');
    if (hasThumbImage) return (itemId: id, type: 'Thumb');
    if (hasPrimaryImage) return (itemId: id, type: 'Primary');
    if (hasSeriesPrimary) return (itemId: seriesId, type: 'Primary');
    return null;
  }

  bool get isSeries => type == 'Series';
  bool get isMovie => type == 'Movie';
  bool get isEpisode => type == 'Episode';

  String get episodeLabel {
    if (parentIndexNumber > 0 || indexNumber > 0) {
      return 'S${parentIndexNumber.toString().padLeft(2, '0')}E${indexNumber.toString().padLeft(2, '0')}';
    }
    return '';
  }

  /// 卡片与列表用的展示标题。
  ///
  /// 单集的 [name] 常常只是「第 3 集」这类，脱离剧集名无法辨认，
  /// 而首页继续观看、媒体库、搜索结果都会直接列出单集，故统一带上剧集名与集号。
  String get displayTitle {
    if (!isEpisode || seriesName.isEmpty) return name;
    final label = episodeLabel;
    return label.isEmpty ? seriesName : '$seriesName - $label';
  }

  String get durationFormatted {
    if (runTimeTicks == 0) return '';
    final totalSeconds = (runTimeTicks / 10000000).round();
    final minutes = totalSeconds ~/ 60;
    final seconds = totalSeconds % 60;
    return '$minutes分${seconds.toString().padLeft(2, '0')}秒';
  }

  List<Person> get directors => people.where((p) => p.type == 'Director').toList();
  List<Person> get actors => people.where((p) => p.type == 'Actor').toList();
  List<Person> get writers => people.where((p) => p.type == 'Writer').toList();

  /// 有效观看进度（0.0 ~ 1.0）：优先用 Emby 下发的 playedPercentage，
  /// 缺失时用 playbackPositionTicks / runTimeTicks 推算。
  double get effectiveProgress {
    final ud = userData;
    if (ud == null) return 0;
    if (ud.progressPercent > 0) return ud.progressPercent.clamp(0.0, 1.0);
    if (ud.playbackPositionTicks > 0 && runTimeTicks > 0) {
      return (ud.playbackPositionTicks / runTimeTicks).clamp(0.0, 1.0);
    }
    return 0;
  }

  String? get imdbId => providerIds['Imdb'];
  String? get tmdbId => providerIds['Tmdb'];
  String? get tvdbId => providerIds['Tvdb'];
}

class UserData {
  final int playbackPositionTicks;
  final int playCount;
  final bool isFavorite;
  final bool played;
  final double playedPercentage;
  final DateTime? lastPlayedDate;

  UserData({
    this.playbackPositionTicks = 0,
    this.playCount = 0,
    this.isFavorite = false,
    this.played = false,
    this.playedPercentage = 0,
    this.lastPlayedDate,
  });

  factory UserData.fromJson(Map<String, dynamic> json) {
    final rawDate = json['LastPlayedDate'];
    return UserData(
      playbackPositionTicks: (json['PlaybackPositionTicks'] as num?)?.toInt() ?? 0,
      playCount: (json['PlayCount'] as num?)?.toInt() ?? 0,
      isFavorite: json['IsFavorite'] as bool? ?? false,
      played: json['Played'] as bool? ?? false,
      playedPercentage: (json['PlayedPercentage'] as num?)?.toDouble() ?? 0,
      lastPlayedDate:
          rawDate is String && rawDate.isNotEmpty ? DateTime.tryParse(rawDate) : null,
    );
  }

  double get progressPercent {
    if (playedPercentage > 0) return playedPercentage / 100.0;
    return 0;
  }
}

class Person {
  final String name;
  final String type;       // Actor, Director, Writer, etc.
  final String? role;      // 角色名
  final String? id;
  final String? primaryImageTag;

  Person({
    required this.name,
    this.type = '',
    this.role,
    this.id,
    this.primaryImageTag,
  });

  factory Person.fromJson(Map<String, dynamic> json) {
    return Person(
      name: json['Name'] as String? ?? '',
      type: json['Type'] as String? ?? '',
      role: json['Role'] as String?,
      id: json['Id'] as String?,
      primaryImageTag: json['PrimaryImageTag'] as String?,
    );
  }

  bool get hasImage => primaryImageTag != null && primaryImageTag!.isNotEmpty;
}

class ItemListResponse {
  final List<MediaItem> items;
  final int totalRecordCount;

  ItemListResponse({
    required this.items,
    required this.totalRecordCount,
  });

  factory ItemListResponse.fromJson(Map<String, dynamic> json) {
    return ItemListResponse(
      items: (json['Items'] as List<dynamic>?)
              ?.map((e) => MediaItem.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
      totalRecordCount: json['TotalRecordCount'] as int? ?? 0,
    );
  }
}

class SearchHint {
  final String id;
  final String name;
  final String type;
  final String overview;
  final double communityRating;
  final int productionYear;
  final String? primaryImageTag;

  /// 当搜索经由 `/Users/{userId}/Items?SearchTerm=...` 返回完整条目时附带，
  /// 点击搜索结果可直接携带完整元数据（剧集 ID、背景图、观看进度等）进入详情页。
  final MediaItem? mediaItem;

  SearchHint({
    required this.id,
    required this.name,
    required this.type,
    this.overview = '',
    this.communityRating = 0,
    this.productionYear = 0,
    this.primaryImageTag,
    this.mediaItem,
  });

  factory SearchHint.fromMediaItem(MediaItem item) {
    return SearchHint(
      id: item.id,
      name: item.displayTitle,
      type: item.type,
      overview: item.overview,
      communityRating: item.communityRating,
      productionYear: item.productionYear,
      primaryImageTag: item.primaryImageTag,
      mediaItem: item,
    );
  }

  factory SearchHint.fromJson(Map<String, dynamic> json) {
    final rawId = json['Id'] ?? json['ItemId'];
    String? primaryTag = json['PrimaryImageTag'] as String?;
    if ((primaryTag == null || primaryTag.isEmpty) &&
        json['ImageTags'] is Map<String, dynamic>) {
      primaryTag = (json['ImageTags'] as Map<String, dynamic>)['Primary'] as String?;
    }
    return SearchHint(
      id: rawId?.toString() ?? '',
      name: json['Name']?.toString() ?? '',
      type: json['Type']?.toString() ?? '',
      overview: json['Overview']?.toString() ?? '',
      communityRating: (json['CommunityRating'] as num?)?.toDouble() ?? 0,
      productionYear: (json['ProductionYear'] as num?)?.toInt() ?? 0,
      primaryImageTag: primaryTag,
    );
  }

  bool get hasImage =>
      (primaryImageTag != null && primaryImageTag!.isNotEmpty) ||
      (mediaItem?.preferredPosterTarget != null);

  MediaItem toMediaItem() {
    if (mediaItem != null) return mediaItem!;
    return MediaItem(
      id: id,
      name: name,
      type: type,
      overview: overview,
      communityRating: communityRating,
      productionYear: productionYear,
      primaryImageTag: primaryImageTag,
    );
  }
}

class SearchResult {
  final List<SearchHint> searchHints;
  final int totalRecordCount;

  SearchResult({
    required this.searchHints,
    required this.totalRecordCount,
  });

  factory SearchResult.fromJson(Map<String, dynamic> json) {
    final rawList = (json['SearchHints'] as List<dynamic>?) ??
        (json['Items'] as List<dynamic>?) ??
        const [];
    final hints = <SearchHint>[];
    for (final entry in rawList) {
      if (entry is Map) {
        final map = Map<String, dynamic>.from(entry);
        final hint = SearchHint.fromJson(map);
        if (hint.id.isNotEmpty) {
          hints.add(hint);
        }
      }
    }
    return SearchResult(
      searchHints: hints,
      totalRecordCount:
          (json['TotalRecordCount'] as num?)?.toInt() ?? hints.length,
    );
  }
}

class MediaStreamInfo {
  final List<MediaSource> mediaSources;
  final String playSessionId;

  MediaStreamInfo({required this.mediaSources, this.playSessionId = ''});

  factory MediaStreamInfo.fromJson(Map<String, dynamic> json) {
    return MediaStreamInfo(
      mediaSources: (json['MediaSources'] as List<dynamic>?)
              ?.map((e) => MediaSource.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
      playSessionId: json['PlaySessionId'] as String? ?? '',
    );
  }
}

class MediaSource {
  final String id;
  final String name;
  final String container;
  final int size;
  final int bitrate;
  final List<MediaStream> mediaStreams;

  MediaSource({
    required this.id,
    required this.name,
    this.container = '',
    this.size = 0,
    this.bitrate = 0,
    this.mediaStreams = const [],
  });

  factory MediaSource.fromJson(Map<String, dynamic> json) {
    return MediaSource(
      id: json['Id'] as String? ?? '',
      name: json['Name'] as String? ?? '',
      container: json['Container'] as String? ?? '',
      size: json['Size'] as int? ?? 0,
      bitrate: json['Bitrate'] as int? ?? 0,
      mediaStreams: (json['MediaStreams'] as List<dynamic>?)
              ?.map((e) => MediaStream.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
    );
  }
}

class MediaStream {
  final String type;
  final String codec;
  final String language;
  final String displayTitle;
  final int width;
  final int height;
  final int bitRate;
  final String channelLayout;
  final int index;

  MediaStream({
    required this.type,
    this.codec = '',
    this.language = '',
    this.displayTitle = '',
    this.width = 0,
    this.height = 0,
    this.bitRate = 0,
    this.channelLayout = '',
    required this.index,
  });

  factory MediaStream.fromJson(Map<String, dynamic> json) {
    return MediaStream(
      type: json['Type'] as String? ?? '',
      codec: json['Codec'] as String? ?? '',
      language: json['Language'] as String? ?? '',
      displayTitle: json['DisplayTitle'] as String? ?? '',
      width: json['Width'] as int? ?? 0,
      height: json['Height'] as int? ?? 0,
      bitRate: json['BitRate'] as int? ?? 0,
      channelLayout: json['ChannelLayout'] as String? ?? '',
      index: json['Index'] as int? ?? 0,
    );
  }

  bool get isVideo => type == 'Video';
  bool get isAudio => type == 'Audio';
  bool get isSubtitle => type == 'Subtitle';

  String get resolution {
    if (width == 0 || height == 0) return '';
    if (height >= 2160) return '4K';
    if (height >= 1080) return '1080p';
    if (height >= 720) return '720p';
    if (height >= 480) return '480p';
    return '${width}x$height';
  }
}

class MediaFolder {
  final String id;
  final String name;
  final String collectionType;
  final String? primaryImageTag;

  MediaFolder({
    required this.id,
    required this.name,
    this.collectionType = '',
    this.primaryImageTag,
  });

  factory MediaFolder.fromJson(Map<String, dynamic> json) {
    String? tag;
    final imageTags = json['ImageTags'];
    if (imageTags is Map<String, dynamic>) {
      tag = imageTags['Primary'] as String?;
    }

    return MediaFolder(
      id: json['Id'] as String? ?? '',
      name: json['Name'] as String? ?? '',
      collectionType: json['CollectionType'] as String? ?? '',
      primaryImageTag: tag,
    );
  }

  bool get hasImage => primaryImageTag != null && primaryImageTag!.isNotEmpty;

  String get itemType {
    switch (collectionType) {
      case 'movies':
        return 'Movie';
      case 'tvshows':
        return 'Series';
      case 'music':
        return 'MusicAlbum,Audio';
      case 'boxsets':
        return 'BoxSet';
      case 'homevideos':
        return 'Video,Movie';
      case 'musicvideos':
        return 'MusicVideo,Video';
      case 'photos':
        return 'Photo,Video';
      case 'books':
        return 'Book';
      default:
        // 混合内容库（如未设分类的动漫/综合库）递归查询时只取顶层可播放条目，
        // 避免返回空串被首页跳过或把 Season/Episode 全部混入网格
        return 'Movie,Series,Video';
    }
  }
}

/// Represents a version of an episode (different media file for the same episode number)
class EpisodeVersion {
  final String id;
  final String name;

  const EpisodeVersion({required this.id, required this.name});
}

/// An episode that may have multiple versions merged together
class MergedEpisode {
  /// The primary MediaItem (preferred version, usually with an image)
  final MediaItem primary;

  /// All available versions of this episode
  final List<EpisodeVersion> versions;

  /// Index of the currently selected version
  int selectedVersionIndex;

  MergedEpisode({
    required this.primary,
    required this.versions,
    this.selectedVersionIndex = 0,
  });

  /// The currently selected version
  EpisodeVersion get selectedVersion => versions[selectedVersionIndex];

  /// Whether this episode has multiple versions
  bool get hasMultipleVersions => versions.length > 1;
}
