import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/media_models.dart';
import 'api_client.dart';

/// 单条本地观看历史记录（支持序列化到 SharedPreferences）。
class WatchHistoryEntry {
  final String id;
  final String name;
  final String type;
  final String overview;
  final double communityRating;
  final int productionYear;
  final int runTimeTicks;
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
  final int positionTicks;
  final bool played;
  final double playedPercentage;
  final DateTime lastPlayedAt;

  const WatchHistoryEntry({
    required this.id,
    required this.name,
    required this.type,
    this.overview = '',
    this.communityRating = 0,
    this.productionYear = 0,
    this.runTimeTicks = 0,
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
    this.positionTicks = 0,
    this.played = false,
    this.playedPercentage = 0,
    required this.lastPlayedAt,
  });

  factory WatchHistoryEntry.fromMediaItem(
    MediaItem item, {
    int? positionTicks,
    int? durationTicks,
    bool? played,
    DateTime? lastPlayedAt,
  }) {
    final effectiveDuration =
        (durationTicks != null && durationTicks > 0)
            ? durationTicks
            : item.runTimeTicks;
    final effectivePosition =
        positionTicks ?? item.userData?.playbackPositionTicks ?? 0;
    double effectivePct = item.userData?.playedPercentage ?? 0;
    if (effectivePosition > 0 && effectiveDuration > 0) {
      effectivePct =
          (effectivePosition / effectiveDuration * 100.0).clamp(0.0, 100.0);
    }
    final effectivePlayed =
        played ??
        item.userData?.played ??
        (effectivePct >= 92.0);

    return WatchHistoryEntry(
      id: item.id,
      name: item.name,
      type: item.type.isNotEmpty ? item.type : 'Movie',
      overview: item.overview,
      communityRating: item.communityRating,
      productionYear: item.productionYear,
      runTimeTicks: effectiveDuration,
      primaryImageTag: item.primaryImageTag,
      backdropImageTag: item.backdropImageTag,
      thumbImageTag: item.thumbImageTag,
      parentBackdropItemId: item.parentBackdropItemId,
      parentBackdropImageTag: item.parentBackdropImageTag,
      seriesPrimaryImageTag: item.seriesPrimaryImageTag,
      albumId: item.albumId,
      albumPrimaryImageTag: item.albumPrimaryImageTag,
      seriesName: item.seriesName,
      indexNumber: item.indexNumber,
      parentIndexNumber: item.parentIndexNumber,
      seriesId: item.seriesId,
      seasonId: item.seasonId,
      positionTicks: effectivePlayed ? 0 : effectivePosition,
      played: effectivePlayed,
      playedPercentage: effectivePlayed ? 100.0 : effectivePct,
      lastPlayedAt: lastPlayedAt ?? DateTime.now(),
    );
  }

  MediaItem toMediaItem() {
    return MediaItem(
      id: id,
      name: name,
      type: type,
      overview: overview,
      communityRating: communityRating,
      productionYear: productionYear,
      runTimeTicks: runTimeTicks,
      primaryImageTag: primaryImageTag,
      backdropImageTag: backdropImageTag,
      thumbImageTag: thumbImageTag,
      parentBackdropItemId: parentBackdropItemId,
      parentBackdropImageTag: parentBackdropImageTag,
      seriesPrimaryImageTag: seriesPrimaryImageTag,
      albumId: albumId,
      albumPrimaryImageTag: albumPrimaryImageTag,
      seriesName: seriesName,
      indexNumber: indexNumber,
      parentIndexNumber: parentIndexNumber,
      seriesId: seriesId,
      seasonId: seasonId,
      userData: UserData(
        playbackPositionTicks: positionTicks,
        playCount: 1,
        played: played,
        playedPercentage: playedPercentage,
        lastPlayedDate: lastPlayedAt,
      ),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'type': type,
        'overview': overview,
        'communityRating': communityRating,
        'productionYear': productionYear,
        'runTimeTicks': runTimeTicks,
        'primaryImageTag': primaryImageTag,
        'backdropImageTag': backdropImageTag,
        'thumbImageTag': thumbImageTag,
        'parentBackdropItemId': parentBackdropItemId,
        'parentBackdropImageTag': parentBackdropImageTag,
        'seriesPrimaryImageTag': seriesPrimaryImageTag,
        'albumId': albumId,
        'albumPrimaryImageTag': albumPrimaryImageTag,
        'seriesName': seriesName,
        'indexNumber': indexNumber,
        'parentIndexNumber': parentIndexNumber,
        'seriesId': seriesId,
        'seasonId': seasonId,
        'positionTicks': positionTicks,
        'played': played,
        'playedPercentage': playedPercentage,
        'lastPlayedAt': lastPlayedAt.toIso8601String(),
      };

  static WatchHistoryEntry? fromJson(Map<String, dynamic> json) {
    final id = json['id']?.toString() ?? '';
    if (id.isEmpty) return null;
    final rawDate = json['lastPlayedAt']?.toString() ?? '';
    return WatchHistoryEntry(
      id: id,
      name: json['name']?.toString() ?? '',
      type: json['type']?.toString() ?? 'Movie',
      overview: json['overview']?.toString() ?? '',
      communityRating: (json['communityRating'] as num?)?.toDouble() ?? 0,
      productionYear: (json['productionYear'] as num?)?.toInt() ?? 0,
      runTimeTicks: (json['runTimeTicks'] as num?)?.toInt() ?? 0,
      primaryImageTag: json['primaryImageTag'] as String?,
      backdropImageTag: json['backdropImageTag'] as String?,
      thumbImageTag: json['thumbImageTag'] as String?,
      parentBackdropItemId: json['parentBackdropItemId']?.toString() ?? '',
      parentBackdropImageTag: json['parentBackdropImageTag'] as String?,
      seriesPrimaryImageTag: json['seriesPrimaryImageTag'] as String?,
      albumId: json['albumId']?.toString() ?? '',
      albumPrimaryImageTag: json['albumPrimaryImageTag'] as String?,
      seriesName: json['seriesName']?.toString() ?? '',
      indexNumber: (json['indexNumber'] as num?)?.toInt() ?? 0,
      parentIndexNumber: (json['parentIndexNumber'] as num?)?.toInt() ?? 0,
      seriesId: json['seriesId']?.toString() ?? '',
      seasonId: json['seasonId']?.toString() ?? '',
      positionTicks: (json['positionTicks'] as num?)?.toInt() ?? 0,
      played: json['played'] as bool? ?? false,
      playedPercentage: (json['playedPercentage'] as num?)?.toDouble() ?? 0,
      lastPlayedAt: DateTime.tryParse(rawDate) ?? DateTime.fromMillisecondsSinceEpoch(0),
    );
  }
}

/// 观看历史服务：本地持久化记录 + 与 Emby 服务端播放记录智能合并去重。
class WatchHistoryService {
  static const String _keyPrefix = 'watch_history_v1_';
  static const int _maxLocalEntries = 100;

  static String _storageKey(String serverUrl, String userId) {
    final normalized = ApiClient.normalizeServerUrl(serverUrl);
    return '$_keyPrefix${normalized}_$userId';
  }

  /// 读取当前账号的本地观看历史（最新在前）。
  Future<List<MediaItem>> loadHistory({
    required String serverUrl,
    required String userId,
  }) async {
    if (serverUrl.isEmpty || userId.isEmpty) return const [];
    final entries = await _readEntries(serverUrl: serverUrl, userId: userId);
    return entries.map((e) => e.toMediaItem()).toList();
  }

  /// 记录或更新一条播放历史（无论播放时长是否超过 Emby 的 5% 阈值均立即写入）。
  Future<void> recordPlayback({
    required String serverUrl,
    required String userId,
    required MediaItem item,
    int? positionTicks,
    int? durationTicks,
    bool? played,
    DateTime? playedAt,
  }) async {
    if (serverUrl.isEmpty || userId.isEmpty || item.id.isEmpty) return;

    final entries = await _readEntries(serverUrl: serverUrl, userId: userId);
    final existingIdx = entries.indexWhere((e) => e.id == item.id);
    final mergedItem = existingIdx >= 0
        ? _mergeMetadata(primary: item, fallback: entries[existingIdx].toMediaItem())
        : item;

    final entry = WatchHistoryEntry.fromMediaItem(
      mergedItem,
      positionTicks: positionTicks,
      durationTicks: durationTicks,
      played: played,
      lastPlayedAt: playedAt ?? DateTime.now(),
    );

    final updated = <WatchHistoryEntry>[
      entry,
      ...entries.where((e) => e.id != item.id),
    ];
    if (updated.length > _maxLocalEntries) {
      updated.removeRange(_maxLocalEntries, updated.length);
    }
    await _writeEntries(serverUrl: serverUrl, userId: userId, entries: updated);
  }

  /// 删除单条本地观看历史。
  Future<void> removeItem({
    required String serverUrl,
    required String userId,
    required String itemId,
  }) async {
    if (serverUrl.isEmpty || userId.isEmpty || itemId.isEmpty) return;
    final entries = await _readEntries(serverUrl: serverUrl, userId: userId);
    final updated = entries.where((e) => e.id != itemId).toList();
    await _writeEntries(serverUrl: serverUrl, userId: userId, entries: updated);
  }

  /// 清空当前账号的全部本地观看历史。
  Future<void> clearHistory({
    required String serverUrl,
    required String userId,
  }) async {
    if (serverUrl.isEmpty || userId.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_storageKey(serverUrl, userId));
  }

  /// 合并「本地播放记录 + Emby 续播列表 + Emby 已观看记录」，按 `item.id` 去重并按最新观看时间倒序排列。
  static List<MediaItem> mergeHistory({
    required List<MediaItem> localHistory,
    required List<MediaItem> resumeItems,
    required List<MediaItem> playedItems,
    int limit = 50,
  }) {
    final byId = <String, MediaItem>{};

    void upsert(MediaItem incoming) {
      if (incoming.id.isEmpty) return;
      final existing = byId[incoming.id];
      if (existing == null) {
        byId[incoming.id] = incoming;
        return;
      }
      final existingTime = existing.userData?.lastPlayedDate;
      final incomingTime = incoming.userData?.lastPlayedDate;
      final incomingIsNewer = incomingTime != null &&
          (existingTime == null || incomingTime.isAfter(existingTime));
      byId[incoming.id] = incomingIsNewer
          ? _mergeMetadata(primary: incoming, fallback: existing)
          : _mergeMetadata(primary: existing, fallback: incoming);
    }

    // 先写入本地历史，再合并服务端续播与已观看列表
    for (final item in localHistory) {
      upsert(item);
    }
    for (final item in resumeItems) {
      upsert(item);
    }
    for (final item in playedItems) {
      upsert(item);
    }

    final merged = byId.values.toList();
    merged.sort((a, b) {
      final ta = a.userData?.lastPlayedDate;
      final tb = b.userData?.lastPlayedDate;
      if (ta != null && tb != null) return tb.compareTo(ta);
      if (ta != null) return -1;
      if (tb != null) return 1;
      return 0;
    });

    if (merged.length > limit) {
      return merged.sublist(0, limit);
    }
    return merged;
  }

  /// 合并两条同 ID 条目的字段，保留 [primary] 的最新播放状态，同时用 [fallback] 补齐缺失的图片/简介/剧集元数据。
  static MediaItem _mergeMetadata({
    required MediaItem primary,
    required MediaItem fallback,
  }) {
    return MediaItem(
      id: primary.id,
      name: primary.name.isNotEmpty ? primary.name : fallback.name,
      type: primary.type.isNotEmpty ? primary.type : fallback.type,
      overview: primary.overview.isNotEmpty ? primary.overview : fallback.overview,
      communityRating: primary.communityRating > 0
          ? primary.communityRating
          : fallback.communityRating,
      officialRating: primary.officialRating.isNotEmpty
          ? primary.officialRating
          : fallback.officialRating,
      genres: primary.genres.isNotEmpty ? primary.genres : fallback.genres,
      productionYear: primary.productionYear > 0
          ? primary.productionYear
          : fallback.productionYear,
      runTimeTicks: primary.runTimeTicks > 0
          ? primary.runTimeTicks
          : fallback.runTimeTicks,
      dateCreated: primary.dateCreated.isNotEmpty
          ? primary.dateCreated
          : fallback.dateCreated,
      primaryImageTag: primary.hasPrimaryImage
          ? primary.primaryImageTag
          : fallback.primaryImageTag,
      backdropImageTag: primary.hasBackdrop
          ? primary.backdropImageTag
          : fallback.backdropImageTag,
      thumbImageTag: primary.hasThumbImage
          ? primary.thumbImageTag
          : fallback.thumbImageTag,
      parentBackdropItemId: primary.parentBackdropItemId.isNotEmpty
          ? primary.parentBackdropItemId
          : fallback.parentBackdropItemId,
      parentBackdropImageTag: primary.hasParentBackdrop
          ? primary.parentBackdropImageTag
          : fallback.parentBackdropImageTag,
      seriesPrimaryImageTag: primary.hasSeriesPrimary
          ? primary.seriesPrimaryImageTag
          : fallback.seriesPrimaryImageTag,
      albumId: primary.albumId.isNotEmpty ? primary.albumId : fallback.albumId,
      albumPrimaryImageTag: primary.hasAlbumPrimary
          ? primary.albumPrimaryImageTag
          : fallback.albumPrimaryImageTag,
      seriesName: primary.seriesName.isNotEmpty
          ? primary.seriesName
          : fallback.seriesName,
      indexNumber: primary.indexNumber > 0
          ? primary.indexNumber
          : fallback.indexNumber,
      parentIndexNumber: primary.parentIndexNumber > 0
          ? primary.parentIndexNumber
          : fallback.parentIndexNumber,
      seriesId: primary.seriesId.isNotEmpty ? primary.seriesId : fallback.seriesId,
      seasonId: primary.seasonId.isNotEmpty ? primary.seasonId : fallback.seasonId,
      userData: primary.userData ?? fallback.userData,
      people: primary.people.isNotEmpty ? primary.people : fallback.people,
      providerIds: primary.providerIds.isNotEmpty
          ? primary.providerIds
          : fallback.providerIds,
      childCount: primary.childCount ?? fallback.childCount,
      status: primary.status ?? fallback.status,
      officialRatingForSort:
          primary.officialRatingForSort ?? fallback.officialRatingForSort,
    );
  }

  Future<List<WatchHistoryEntry>> _readEntries({
    required String serverUrl,
    required String userId,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_storageKey(serverUrl, userId));
      if (raw == null || raw.isEmpty) return const [];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      final list = <WatchHistoryEntry>[];
      for (final item in decoded) {
        if (item is Map) {
          final parsed = WatchHistoryEntry.fromJson(
            Map<String, dynamic>.from(item),
          );
          if (parsed != null) list.add(parsed);
        }
      }
      return list;
    } catch (e) {
      debugPrint('[WatchHistoryService] failed to read entries: $e');
      return const [];
    }
  }

  Future<void> _writeEntries({
    required String serverUrl,
    required String userId,
    required List<WatchHistoryEntry> entries,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _storageKey(serverUrl, userId),
        jsonEncode(entries.map((e) => e.toJson()).toList()),
      );
    } catch (e) {
      debugPrint('[WatchHistoryService] failed to write entries: $e');
    }
  }
}
