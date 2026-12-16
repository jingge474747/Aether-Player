import 'dart:io' show Platform;

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;

import '../models/auth_models.dart';
import '../models/media_models.dart';
import '../models/playback_models.dart';

/// Pure-Dart direct Emby/Jellyfin API client.
///
/// Connects directly from the client device (iOS / Android / Windows / macOS /
/// Linux) to the user's Emby server without requiring a local Go proxy process.
class ApiClient {
  static const String _clientName = 'Aether';
  static const String _clientVersion = '1.0.0';

  /// Active Emby session metadata used as fallback by static image URL helpers.
  static String _activeServerUrl = '';
  static String _activeToken = '';

  static String get activeServerUrl => _activeServerUrl;
  static String get activeToken => _activeToken;

  /// Updates the active Emby server session for image URL generation.
  static void setActiveSession({required String serverUrl, String? token}) {
    final normalized = normalizeServerUrl(serverUrl);
    if (normalized.isNotEmpty) {
      _activeServerUrl = normalized;
    }
    if (token != null && token.isNotEmpty) {
      _activeToken = token;
    }
  }

  /// Clears cached session metadata on logout.
  static void clearActiveSession() {
    _activeServerUrl = '';
    _activeToken = '';
  }

  /// Normalizes a user-entered Emby server URL (trims whitespace, removes
  /// trailing slashes, and prepends `http://` when no scheme is provided).
  static String normalizeServerUrl(String raw) {
    var trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    if (!trimmed.startsWith('http://') && !trimmed.startsWith('https://')) {
      trimmed = 'http://$trimmed';
    }
    while (trimmed.endsWith('/')) {
      trimmed = trimmed.substring(0, trimmed.length - 1);
    }
    return trimmed;
  }

  /// Returns a human-readable platform device label for Emby session headers.
  static String get _deviceName {
    if (kIsWeb) return 'Web';
    if (Platform.isIOS) return 'iPhone';
    if (Platform.isAndroid) return 'Android';
    if (Platform.isWindows) return 'Windows';
    if (Platform.isMacOS) return 'macOS';
    if (Platform.isLinux) return 'Linux';
    return 'AetherDevice';
  }

  static String get _deviceId => 'Aether-${_deviceName.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '')}';

  /// Builds the standard `X-Emby-Authorization` header value.
  static String buildAuthHeader({String? token}) {
    final base =
        'MediaBrowser Client="$_clientName", Device="$_deviceName", DeviceId="$_deviceId", Version="$_clientVersion"';
    if (token != null && token.isNotEmpty) {
      return '$base, Token="$token"';
    }
    return base;
  }

  /// Builds request headers for direct Emby API calls.
  static Map<String, String> _headers({String? token}) {
    final headers = <String, String>{
      'X-Emby-Authorization': buildAuthHeader(token: token),
      'Accept': 'application/json',
    };
    if (token != null && token.isNotEmpty) {
      headers['X-Emby-Token'] = token;
    }
    return headers;
  }

  /// Strips proxy-only headers (`X-Emby-Server`) and returns minimal safe
  /// headers for `Image.network` requests (`api_key` is carried in the URL,
  /// avoiding custom `X-Emby-*` header forwarding errors on CDN/302 redirects).
  static Map<String, String> sanitizeImageHeaders([
    Map<String, String> raw = const {},
  ]) {
    return {
      'Accept': raw['Accept'] ?? 'image/*',
      'User-Agent': '$_clientName/$_clientVersion',
    };
  }

  /// Builds a direct Emby image URL for an item.
  static String directImageUrl(
    String itemId, {
    required String serverUrl,
    String? token,
    String type = 'Primary',
    int? maxWidth,
  }) {
    final normalizedArg = normalizeServerUrl(serverUrl);
    final base =
        normalizedArg.isNotEmpty ? normalizedArg : _activeServerUrl;
    if (base.isEmpty || itemId.isEmpty) return '';

    final effectiveToken = (token != null && token.isNotEmpty)
        ? token
        : _activeToken;
    final query = <String, String>{'Quality': '90'};
    if (maxWidth != null && maxWidth > 0) {
      query['MaxWidth'] = '$maxWidth';
    }
    if (effectiveToken.isNotEmpty) {
      query['api_key'] = effectiveToken;
    }

    final uri = Uri.tryParse(
      '$base/Items/${Uri.encodeComponent(itemId)}/Images/${Uri.encodeComponent(type)}',
    );
    if (uri == null) return '';
    return uri.replace(queryParameters: query).toString();
  }

  /// Direct Emby image URL helper with exact tear-off signature compatibility
  /// for `MediaCard.imageUrlBuilder` and `SearchHintCard.imageUrlBuilder`.
  ///
  /// Uses the active Emby session URL set upon login / auto-login / API calls.
  static String imageProxyUrl(
    String itemId, {
    String type = 'Primary',
    int? maxWidth,
  }) {
    return directImageUrl(
      itemId,
      serverUrl: _activeServerUrl,
      token: _activeToken,
      type: type,
      maxWidth: maxWidth,
    );
  }

  /// Resolves the best poster/card image URL for a [MediaItem] (automatically
  /// falling back to Thumb / Series Primary / Album Primary / Parent Backdrop).
  static String posterImageUrl(
    MediaItem item, {
    String? serverUrl,
    String? token,
    int maxWidth = 360,
  }) {
    final target = item.preferredPosterTarget;
    if (target == null) return '';
    return directImageUrl(
      target.itemId,
      serverUrl: serverUrl ?? _activeServerUrl,
      token: token,
      type: target.type,
      maxWidth: maxWidth,
    );
  }

  /// Resolves the best wide/hero backdrop URL for a [MediaItem] (for Episodes,
  /// automatically falls back to Series `ParentBackdropItemId` or Episode still).
  static String heroImageUrl(
    MediaItem item, {
    String? serverUrl,
    String? token,
    int maxWidth = 960,
  }) {
    final target = item.preferredBackdropTarget;
    if (target == null) return '';
    return directImageUrl(
      target.itemId,
      serverUrl: serverUrl ?? _activeServerUrl,
      token: token,
      type: target.type,
      maxWidth: maxWidth,
    );
  }

  /// Resolves a cover image URL for an Emby library ([MediaFolder]), falling
  /// back to the first media item's backdrop/poster if Emby hasn't generated a
  /// library collage image yet.
  static String libraryImageUrl(
    MediaFolder lib, {
    List<MediaItem>? fallbackItems,
    String? serverUrl,
    String? token,
    int maxWidth = 600,
  }) {
    if (lib.hasImage) {
      return directImageUrl(
        lib.id,
        serverUrl: serverUrl ?? _activeServerUrl,
        token: token,
        type: 'Primary',
        maxWidth: maxWidth,
      );
    }
    if (fallbackItems != null) {
      for (final item in fallbackItems) {
        final url = heroImageUrl(
          item,
          serverUrl: serverUrl,
          token: token,
          maxWidth: maxWidth,
        );
        if (url.isNotEmpty) return url;
      }
    }
    return '';
  }

  /// Resolves an Emby relative URL (such as `DirectStreamUrl`, `TranscodingUrl`,
  /// or `DeliveryUrl`) against [serverUrl] and ensures `api_key` is present so
  /// libmpv handles HTTP 302 redirects cleanly.
  static String resolveEmbyUrl(
    String serverUrl,
    String rawUrl, {
    String? token,
  }) {
    if (rawUrl.isEmpty) return '';
    final base = normalizeServerUrl(serverUrl);
    var resolved = rawUrl;
    if (!rawUrl.startsWith('http://') && !rawUrl.startsWith('https://')) {
      final path = rawUrl.startsWith('/') ? rawUrl : '/$rawUrl';
      final baseUri = Uri.tryParse(base);
      final basePath = (baseUri?.path ?? '').replaceAll(RegExp(r'/+$'), '');
      // 反向代理挂子路径（如 https://host/emby）时，Emby 下发的 DirectStreamUrl
      // 常已自带 /emby/videos/... 前缀，直接拼接会变成 /emby/emby/... 导致 404。
      if (baseUri != null &&
          basePath.isNotEmpty &&
          (path == basePath || path.startsWith('$basePath/'))) {
        resolved = '${baseUri.origin}$path';
      } else {
        resolved = '$base$path';
      }
    }

    if (token != null && token.isNotEmpty) {
      final uri = Uri.tryParse(resolved);
      if (uri != null &&
          !uri.queryParameters.containsKey('api_key') &&
          !uri.queryParameters.containsKey('ApiKey')) {
        final nextParams = Map<String, String>.from(uri.queryParameters);
        nextParams['api_key'] = token;
        return uri.replace(queryParameters: nextParams).toString();
      }
    }
    return resolved;
  }

  final Dio _dio;

  ApiClient({Dio? dio}) : _dio = dio ?? Dio() {
    _dio.options.connectTimeout = const Duration(seconds: 12);
    _dio.options.receiveTimeout = const Duration(seconds: 15);
  }

  String _formatDioError(DioException e) {
    final status = e.response?.statusCode;
    if (status != null) {
      return 'HTTP $status (${e.message ?? e.type.name})';
    }
    return e.message ?? e.type.name;
  }

  /// Builds the MKV-first Direct Play `DeviceProfile` sent to Emby
  /// `/Items/{Id}/PlaybackInfo`.
  ///
  /// Advertises full libmpv container/codec/subtitle capabilities so Emby
  /// prioritizes Direct Play for MKV, 4K/8K HEVC/AV1, lossless/surround audio,
  /// and embedded ASS/SRT/PGS subtitles instead of forcing server transcoding.
  Map<String, dynamic> _buildDeviceProfile() {
    return {
      'Name': 'Aether Player ($_deviceName)',
      'Id': _deviceId,
      'Type': 'DigitalMediaPlayer',
      'DirectPlayProfiles': [
        {
          'Container':
              'mkv,mp4,m4v,avi,mov,wmv,flv,webm,ts,m2ts,mpg,mpeg,3gp,ogv',
          'VideoCodec':
              'h264,hevc,h265,mpeg4,mpeg2video,vp8,vp9,av1,vc1,msmpeg4,h263',
          'AudioCodec':
              'aac,mp3,ac3,eac3,dts,dca,truehd,flac,alac,opus,vorbis,pcm_s16le,pcm_s24le,wavpack,wma,wmav2',
          'Type': 'Video',
        },
        {
          'Container': 'mp3,flac,aac,m4a,wav,ogg,opus,wma,alac,aiff,ape',
          'AudioCodec': 'mp3,flac,aac,alac,pcm,vorbis,opus,wma,ape',
          'Type': 'Audio',
        },
      ],
      'DirectStreamingProfiles': [
        {
          'Container': 'mkv,ts,mpegts',
          'VideoCodec': 'h264,hevc,h265,av1,vp9,mpeg2video',
          'AudioCodec': 'aac,mp3,ac3,eac3,dts,flac,opus',
          'Type': 'Video',
        },
      ],
      'TranscodingProfiles': [
        {
          'Container': 'ts',
          'Type': 'Video',
          'VideoCodec': 'h264',
          'AudioCodec': 'aac,mp3',
          'MaxAudioChannels': 6,
          'Protocol': 'hls',
          'MinSegments': 1,
          'CopyTimestamps': true,
        },
        {
          'Container': 'mp3',
          'Type': 'Audio',
          'AudioCodec': 'mp3',
          'MaxAudioChannels': 2,
          'Protocol': 'http',
        },
      ],
      'CodecProfiles': const <Map<String, dynamic>>[],
      'SubtitleProfiles': const [
        {'Format': 'srt', 'Method': 'External'},
        {'Format': 'ass', 'Method': 'External'},
        {'Format': 'ssa', 'Method': 'External'},
        {'Format': 'subrip', 'Method': 'External'},
        {'Format': 'vtt', 'Method': 'External'},
        {'Format': 'sub', 'Method': 'External'},
        {'Format': 'smi', 'Method': 'External'},
        {'Format': 'srt', 'Method': 'Embed'},
        {'Format': 'ass', 'Method': 'Embed'},
        {'Format': 'ssa', 'Method': 'Embed'},
        {'Format': 'subrip', 'Method': 'Embed'},
        {'Format': 'pgssub', 'Method': 'Embed'},
        {'Format': 'dvdsub', 'Method': 'Embed'},
        {'Format': 'dvbsub', 'Method': 'Embed'},
        {'Format': 'pgs', 'Method': 'Embed'},
        {'Format': 'vtt', 'Method': 'Embed'},
        {'Format': 'sub', 'Method': 'Embed'},
        {'Format': 'smi', 'Method': 'Embed'},
      ],
    };
  }

  /// Normalizes Emby's raw `PlaybackInfo` payload so every `MediaSource` has
  /// absolute URLs (with `api_key`) and an explicit Direct Play URL for MKV.
  Map<String, dynamic> _normalizePlaybackInfoJson(
    Map<String, dynamic> raw, {
    required String serverUrl,
    required String token,
    required String itemId,
  }) {
    final base = normalizeServerUrl(serverUrl);
    final rawSources = raw['MediaSources'];
    if (rawSources is! List) return raw;

    final normalizedSources = rawSources.map((entry) {
      if (entry is! Map<String, dynamic>) return entry;
      final source = Map<String, dynamic>.from(entry);
      final sourceId = (source['Id'] as String?) ?? itemId;
      final container = ((source['Container'] as String?) ?? '').trim();
      final supportsDirectPlay = source['SupportsDirectPlay'] as bool? ?? true;

      var directUrl = (source['DirectStreamUrl'] as String?) ?? '';
      if (directUrl.isNotEmpty) {
        directUrl = resolveEmbyUrl(base, directUrl, token: token);
      } else if (supportsDirectPlay) {
        final ext = container.isNotEmpty ? container : 'mkv';
        directUrl =
            '$base/Videos/${Uri.encodeComponent(itemId)}/stream.${Uri.encodeComponent(ext)}'
            '?Static=true&MediaSourceId=${Uri.encodeQueryComponent(sourceId)}'
            '&api_key=${Uri.encodeQueryComponent(token)}';
      }
      source['DirectStreamUrl'] = directUrl;

      final transcodeUrl = (source['TranscodingUrl'] as String?) ?? '';
      if (transcodeUrl.isNotEmpty) {
        source['TranscodingUrl'] =
            resolveEmbyUrl(base, transcodeUrl, token: token);
      }

      final rawStreams = source['MediaStreams'];
      if (rawStreams is List) {
        source['MediaStreams'] = rawStreams.map((s) {
          if (s is! Map<String, dynamic>) return s;
          final stream = Map<String, dynamic>.from(s);
          final deliveryUrl = (stream['DeliveryUrl'] as String?) ?? '';
          if (deliveryUrl.isNotEmpty) {
            stream['DeliveryUrl'] =
                resolveEmbyUrl(base, deliveryUrl, token: token);
          }
          return stream;
        }).toList();
      }

      return source;
    }).toList();

    return {
      ...raw,
      'MediaSources': normalizedSources,
    };
  }

  // --- Auth ---

  Future<ServerInfo> testConnection(String serverUrl) async {
    final base = normalizeServerUrl(serverUrl);
    if (base.isEmpty) {
      throw Exception('服务器地址不能为空');
    }
    try {
      final response = await _dio.get(
        '$base/System/Info/Public',
        options: Options(headers: _headers()),
      );
      return ServerInfo.fromJson(response.data as Map<String, dynamic>);
    } on DioException catch (e) {
      throw Exception('Failed to connect: ${_formatDioError(e)}');
    }
  }

  Future<AuthResult> login(
    String serverUrl,
    String username,
    String password,
  ) async {
    final base = normalizeServerUrl(serverUrl);
    if (base.isEmpty) {
      throw Exception('服务器地址不能为空');
    }
    try {
      final response = await _dio.post(
        '$base/Users/AuthenticateByName',
        data: {
          'Username': username,
          'Pw': password,
        },
        options: Options(
          headers: {
            ..._headers(),
            'Content-Type': 'application/json',
          },
        ),
      );
      final data = Map<String, dynamic>.from(response.data as Map);
      final token = (data['AccessToken'] as String?) ?? '';

      // Emby's AuthenticateByName does not embed full ServerInfo; fetch it
      // best-effort so saved server cards show the server name & version.
      ServerInfo serverInfo = ServerInfo(
        serverName: Uri.tryParse(base)?.host ?? 'Emby Server',
        version: '',
        id: (data['ServerId'] as String?) ?? '',
      );
      try {
        serverInfo = await testConnection(base);
      } catch (_) {
        // Keep fallback ServerInfo if /System/Info/Public is restricted.
      }

      setActiveSession(serverUrl: base, token: token);

      return AuthResult(
        token: token,
        user: UserInfo.fromJson(
          (data['User'] as Map?)?.cast<String, dynamic>() ?? const {},
        ),
        server: serverInfo,
        serverUrl: base,
      );
    } on DioException catch (e) {
      throw Exception('Login failed: ${_formatDioError(e)}');
    }
  }

  // --- Library ---

  Future<List<MediaFolder>> getUserViews({
    required String serverUrl,
    required String token,
    required String userId,
  }) async {
    final base = normalizeServerUrl(serverUrl);
    setActiveSession(serverUrl: base, token: token);
    try {
      final response = await _dio.get(
        '$base/Users/${Uri.encodeComponent(userId)}/Views',
        options: Options(headers: _headers(token: token)),
      );
      final items = (response.data['Items'] as List<dynamic>?)
              ?.map((e) => MediaFolder.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [];
      return items;
    } on DioException catch (e) {
      throw Exception('Failed to get user views: ${_formatDioError(e)}');
    }
  }

  Future<ItemListResponse> getResumeItems({
    required String serverUrl,
    required String token,
    required String userId,
    int limit = 20,
  }) async {
    final base = normalizeServerUrl(serverUrl);
    setActiveSession(serverUrl: base, token: token);
    try {
      final response = await _dio.get(
        '$base/Users/${Uri.encodeComponent(userId)}/Items/Resume',
        queryParameters: {
          'Limit': limit,
          'Recursive': true,
          'Fields':
              'Overview,Genres,People,ProviderIds,UserData,MediaStreams,PrimaryImageAspectRatio',
        },
        options: Options(headers: _headers(token: token)),
      );
      return ItemListResponse.fromJson(response.data as Map<String, dynamic>);
    } on DioException catch (e) {
      throw Exception('Failed to get resume items: ${_formatDioError(e)}');
    }
  }

  Future<ItemListResponse> getSeasons({
    required String serverUrl,
    required String token,
    required String userId,
    required String seriesId,
  }) async {
    final base = normalizeServerUrl(serverUrl);
    setActiveSession(serverUrl: base, token: token);
    try {
      final response = await _dio.get(
        '$base/Shows/${Uri.encodeComponent(seriesId)}/Seasons',
        queryParameters: {
          'UserId': userId,
          'Fields': 'UserData,ChildCount',
        },
        options: Options(headers: _headers(token: token)),
      );
      return ItemListResponse.fromJson(response.data as Map<String, dynamic>);
    } on DioException catch (e) {
      throw Exception('Failed to get seasons: ${_formatDioError(e)}');
    }
  }

  Future<ItemListResponse> getEpisodes({
    required String serverUrl,
    required String token,
    required String userId,
    required String seriesId,
    required String seasonId,
    int limit = 500,
  }) async {
    final base = normalizeServerUrl(serverUrl);
    setActiveSession(serverUrl: base, token: token);
    try {
      final response = await _dio.get(
        '$base/Shows/${Uri.encodeComponent(seriesId)}/Episodes',
        queryParameters: {
          'UserId': userId,
          'SeasonId': seasonId,
          'Fields': 'Overview,UserData,MediaStreams,People,ProviderIds',
          'Limit': limit,
        },
        options: Options(headers: _headers(token: token)),
      );
      return ItemListResponse.fromJson(response.data as Map<String, dynamic>);
    } on DioException catch (e) {
      throw Exception('Failed to get episodes: ${_formatDioError(e)}');
    }
  }

  Future<ItemListResponse> getItems({
    required String serverUrl,
    required String token,
    required String userId,
    int startIndex = 0,
    int limit = 20,
    String sortBy = 'DateCreated',
    String sortOrder = 'Descending',
    String? includeItemTypes,
    bool recursive = true,
    String? searchTerm,
    String? parentId,
    String? fields,
  }) async {
    final base = normalizeServerUrl(serverUrl);
    setActiveSession(serverUrl: base, token: token);
    try {
      final queryParams = <String, dynamic>{
        'StartIndex': startIndex,
        'Limit': limit,
        'SortBy': sortBy,
        'SortOrder': sortOrder,
        'Recursive': recursive,
      };
      if (includeItemTypes != null && includeItemTypes.isNotEmpty) {
        queryParams['IncludeItemTypes'] = includeItemTypes;
      }
      if (searchTerm != null && searchTerm.isNotEmpty) {
        queryParams['SearchTerm'] = searchTerm;
      }
      if (parentId != null && parentId.isNotEmpty) {
        queryParams['ParentId'] = parentId;
      }
      queryParams['Fields'] = (fields != null && fields.isNotEmpty)
          ? fields
          : 'Overview,Genres,ChildCount,Status,UserData,PrimaryImageAspectRatio';

      final response = await _dio.get(
        '$base/Users/${Uri.encodeComponent(userId)}/Items',
        queryParameters: queryParams,
        options: Options(headers: _headers(token: token)),
      );
      return ItemListResponse.fromJson(response.data as Map<String, dynamic>);
    } on DioException catch (e) {
      throw Exception('Failed to get items: ${_formatDioError(e)}');
    }
  }

  Future<MediaItem> getItemDetail({
    required String serverUrl,
    required String token,
    required String userId,
    required String itemId,
  }) async {
    final base = normalizeServerUrl(serverUrl);
    setActiveSession(serverUrl: base, token: token);
    try {
      final response = await _dio.get(
        '$base/Users/${Uri.encodeComponent(userId)}/Items/${Uri.encodeComponent(itemId)}',
        queryParameters: const {
          'Fields':
              'MediaStreams,People,ProviderIds,Overview,Genres,ChildCount,Status,UserData,PrimaryImageAspectRatio',
        },
        options: Options(headers: _headers(token: token)),
      );
      return MediaItem.fromJson(response.data as Map<String, dynamic>);
    } on DioException catch (e) {
      throw Exception('Failed to get item detail: ${_formatDioError(e)}');
    }
  }

  Future<ItemListResponse> getRecentlyPlayedItems({
    required String serverUrl,
    required String token,
    required String userId,
    int limit = 25,
  }) async {
    final base = normalizeServerUrl(serverUrl);
    setActiveSession(serverUrl: base, token: token);
    try {
      final response = await _dio.get(
        '$base/Users/${Uri.encodeComponent(userId)}/Items',
        queryParameters: {
          'Recursive': true,
          'Filters': 'IsPlayed',
          'IncludeItemTypes': 'Movie,Episode,Video',
          'SortBy': 'DatePlayed',
          'SortOrder': 'Descending',
          'Limit': limit,
          'Fields':
              'Overview,Genres,People,ProviderIds,UserData,MediaStreams,PrimaryImageAspectRatio',
        },
        options: Options(headers: _headers(token: token)),
      );
      return ItemListResponse.fromJson(response.data as Map<String, dynamic>);
    } on DioException catch (e) {
      throw Exception(
        'Failed to get recently played items: ${_formatDioError(e)}',
      );
    }
  }

  Future<SearchResult> search({
    required String serverUrl,
    required String token,
    required String userId,
    required String term,
    int limit = 30,
  }) async {
    final base = normalizeServerUrl(serverUrl);
    setActiveSession(serverUrl: base, token: token);

    // Emby 4.8+ 已弃用/移除了旧版 /Search/Hints 接口（或返回整型 Id 导致解析异常），
    // 标准通用搜索接口为 /Users/{userId}/Items?SearchTerm=...&Recursive=true。
    // 主路径失败时再自动降级尝试旧版 /Search/Hints，最大程度兼容各版本 Emby / Jellyfin。
    try {
      final response = await _dio.get(
        '$base/Users/${Uri.encodeComponent(userId)}/Items',
        queryParameters: {
          'SearchTerm': term,
          'Recursive': true,
          'IncludeItemTypes':
              'Movie,Series,Episode,BoxSet,Video,MusicAlbum,Audio',
          'Limit': limit,
          'Fields':
              'Overview,Genres,UserData,PrimaryImageAspectRatio,MediaStreams',
          'EnableImageTypes': 'Primary,Backdrop,Thumb',
        },
        options: Options(headers: _headers(token: token)),
      );
      final listResp = ItemListResponse.fromJson(
        Map<String, dynamic>.from(response.data as Map),
      );
      return SearchResult(
        searchHints: listResp.items.map(SearchHint.fromMediaItem).toList(),
        totalRecordCount: listResp.totalRecordCount,
      );
    } catch (primaryError) {
      try {
        final fallback = await _dio.get(
          '$base/Search/Hints',
          queryParameters: {
            'UserId': userId,
            'SearchTerm': term,
            'Limit': limit,
          },
          options: Options(headers: _headers(token: token)),
        );
        return SearchResult.fromJson(
          Map<String, dynamic>.from(fallback.data as Map),
        );
      } on DioException catch (e) {
        throw Exception('Search failed: ${_formatDioError(e)}');
      } catch (_) {
        if (primaryError is DioException) {
          throw Exception('Search failed: ${_formatDioError(primaryError)}');
        }
        rethrow;
      }
    }
  }

  // --- Playback ---

  Future<Map<String, dynamic>> _fetchPlaybackInfoRaw({
    required String serverUrl,
    required String token,
    required String userId,
    required String itemId,
  }) async {
    final base = normalizeServerUrl(serverUrl);
    setActiveSession(serverUrl: base, token: token);
    final response = await _dio.post(
      '$base/Items/${Uri.encodeComponent(itemId)}/PlaybackInfo',
      queryParameters: {
        'UserId': userId,
      },
      data: {
        'UserId': userId,
        'DeviceId': _deviceId,
        'MaxStreamingBitrate': 140000000,
        'AutoOpenLiveStream': true,
        'IsPlayback': true,
        'DeviceProfile': _buildDeviceProfile(),
      },
      options: Options(
        headers: {
          ..._headers(token: token),
          'Content-Type': 'application/json',
        },
      ),
    );
    return _normalizePlaybackInfoJson(
      response.data as Map<String, dynamic>,
      serverUrl: base,
      token: token,
      itemId: itemId,
    );
  }

  Future<MediaStreamInfo> getPlaybackInfo({
    required String serverUrl,
    required String token,
    required String userId,
    required String itemId,
  }) async {
    try {
      final normalized = await _fetchPlaybackInfoRaw(
        serverUrl: serverUrl,
        token: token,
        userId: userId,
        itemId: itemId,
      );
      return MediaStreamInfo.fromJson(normalized);
    } on DioException catch (e) {
      throw Exception('Failed to get playback info: ${_formatDioError(e)}');
    }
  }

  /// Fetches full Emby PlaybackInfo (with resolved absolute DirectStreamUrl /
  /// TranscodingUrl / external subtitle DeliveryUrl).
  Future<PlaybackInfo> getPlaybackInfoFull(
    String itemId, {
    required String serverUrl,
    required String token,
    required String userId,
  }) async {
    try {
      final normalized = await _fetchPlaybackInfoRaw(
        serverUrl: serverUrl,
        token: token,
        userId: userId,
        itemId: itemId,
      );
      return PlaybackInfo.fromJson(normalized);
    } on DioException catch (e) {
      throw Exception('Failed to get playback info: ${_formatDioError(e)}');
    }
  }

  Future<String> getTranscodeStreamUrl(
    String itemId, {
    int? maxBitrate,
    int? maxHeight,
    String? mediaSourceId,
    String? playSessionId,
    required String serverUrl,
    required String token,
  }) async {
    final base = normalizeServerUrl(serverUrl);
    final params = <String, String>{
      'api_key': token,
      'DeviceId': _deviceId,
      'VideoCodec': 'h264',
      'AudioCodec': 'aac',
      'SegmentContainer': 'ts',
      'MinSegments': '1',
      'MaxStreamingBitrate': '${maxBitrate ?? 20000000}',
    };
    if (mediaSourceId != null && mediaSourceId.isNotEmpty) {
      params['MediaSourceId'] = mediaSourceId;
    }
    if (playSessionId != null && playSessionId.isNotEmpty) {
      params['PlaySessionId'] = playSessionId;
    }
    if (maxHeight != null && maxHeight > 0) {
      params['MaxHeight'] = '$maxHeight';
    }
    return Uri.parse('$base/Videos/${Uri.encodeComponent(itemId)}/master.m3u8')
        .replace(queryParameters: params)
        .toString();
  }

  // --- Playback Reporting ---

  /// Builds a direct-play video stream URL (defaults to MKV-friendly static stream).
  Future<String> getVideoStreamUrl({
    required String serverUrl,
    required String token,
    required String itemId,
    String container = 'mkv',
    String? mediaSourceId,
  }) async {
    final base = normalizeServerUrl(serverUrl);
    final ext = container.trim().isNotEmpty ? container.trim() : 'mkv';
    final params = <String, String>{
      'Static': 'true',
      'api_key': token,
    };
    if (mediaSourceId != null && mediaSourceId.isNotEmpty) {
      params['MediaSourceId'] = mediaSourceId;
    }
    return Uri.parse(
      '$base/Videos/${Uri.encodeComponent(itemId)}/stream.${Uri.encodeComponent(ext)}',
    ).replace(queryParameters: params).toString();
  }

  /// Reports playback started directly to Emby `/Sessions/Playing`.
  Future<void> reportPlaybackStarted({
    required String serverUrl,
    required String token,
    required String itemId,
    String mediaSourceId = '',
    String playSessionId = '',
  }) async {
    final base = normalizeServerUrl(serverUrl);
    try {
      await _dio.post(
        '$base/Sessions/Playing',
        data: {
          'ItemId': itemId,
          'MediaSourceId': mediaSourceId,
          'PlaySessionId': playSessionId,
          'CanSeek': true,
          'IsPaused': false,
        },
        options: Options(
          headers: {
            ..._headers(token: token),
            'Content-Type': 'application/json',
          },
        ),
      );
    } on DioException catch (e) {
      throw Exception('Failed to report playback started: ${_formatDioError(e)}');
    }
  }

  /// Reports playback progress directly to Emby `/Sessions/Playing/Progress`.
  Future<void> reportPlaybackProgress({
    required String serverUrl,
    required String token,
    required String itemId,
    required int positionTicks,
    bool isPaused = false,
    String mediaSourceId = '',
    String playSessionId = '',
  }) async {
    final base = normalizeServerUrl(serverUrl);
    try {
      await _dio.post(
        '$base/Sessions/Playing/Progress',
        data: {
          'ItemId': itemId,
          'MediaSourceId': mediaSourceId,
          'PlaySessionId': playSessionId,
          'PositionTicks': positionTicks,
          'IsPaused': isPaused,
          'CanSeek': true,
        },
        options: Options(
          headers: {
            ..._headers(token: token),
            'Content-Type': 'application/json',
          },
        ),
      );
    } on DioException catch (e) {
      throw Exception('Failed to report playback progress: ${_formatDioError(e)}');
    }
  }

  /// Reports playback stopped directly to Emby `/Sessions/Playing/Stopped`.
  Future<void> reportPlaybackStopped({
    required String serverUrl,
    required String token,
    required String itemId,
    required int positionTicks,
    String mediaSourceId = '',
    String playSessionId = '',
  }) async {
    final base = normalizeServerUrl(serverUrl);
    try {
      await _dio.post(
        '$base/Sessions/Playing/Stopped',
        data: {
          'ItemId': itemId,
          'MediaSourceId': mediaSourceId,
          'PlaySessionId': playSessionId,
          'PositionTicks': positionTicks,
        },
        options: Options(
          headers: {
            ..._headers(token: token),
            'Content-Type': 'application/json',
          },
        ),
      );
    } on DioException catch (e) {
      throw Exception('Failed to report playback stopped: ${_formatDioError(e)}');
    }
  }

  // --- Audio ---

  /// Builds a direct-play audio stream URL.
  Future<String> getAudioStreamUrl({
    required String serverUrl,
    required String token,
    required String itemId,
  }) async {
    final base = normalizeServerUrl(serverUrl);
    return Uri.parse('$base/Audio/${Uri.encodeComponent(itemId)}/stream')
        .replace(queryParameters: {'Static': 'true', 'api_key': token})
        .toString();
  }

  // --- Favorites ---

  /// Toggles favorite status directly on Emby.
  Future<bool> toggleFavorite({
    required String serverUrl,
    required String token,
    required String userId,
    required String itemId,
    required bool isFavorite,
  }) async {
    final base = normalizeServerUrl(serverUrl);
    final action = isFavorite ? 'UnmarkFavorite' : 'MarkFavorite';
    try {
      await _dio.post(
        '$base/Users/${Uri.encodeComponent(userId)}/Items/${Uri.encodeComponent(itemId)}/$action',
        options: Options(
          headers: {
            ..._headers(token: token),
            'Content-Type': 'application/json',
          },
        ),
      );
      return !isFavorite;
    } on DioException catch (e) {
      throw Exception('Failed to toggle favorite: ${_formatDioError(e)}');
    }
  }

  /// Gets all favorite items for the user directly from Emby.
  Future<ItemListResponse> getFavoriteItems({
    required String serverUrl,
    required String token,
    required String userId,
    int limit = 50,
  }) async {
    final base = normalizeServerUrl(serverUrl);
    setActiveSession(serverUrl: base, token: token);
    try {
      final response = await _dio.get(
        '$base/Users/${Uri.encodeComponent(userId)}/Items',
        queryParameters: {
          'Filters': 'IsFavorite',
          'Limit': limit,
          'Recursive': true,
          'Fields': 'UserData',
        },
        options: Options(headers: _headers(token: token)),
      );
      return ItemListResponse.fromJson(response.data as Map<String, dynamic>);
    } on DioException catch (e) {
      throw Exception('Failed to get favorites: ${_formatDioError(e)}');
    }
  }

  // --- User Profile ---

  /// Gets detailed user profile information directly from Emby.
  Future<Map<String, dynamic>> getUserProfile({
    required String serverUrl,
    required String token,
    required String userId,
  }) async {
    final base = normalizeServerUrl(serverUrl);
    setActiveSession(serverUrl: base, token: token);
    try {
      final response = await _dio.get(
        '$base/Users/${Uri.encodeComponent(userId)}',
        options: Options(headers: _headers(token: token)),
      );
      return response.data as Map<String, dynamic>;
    } on DioException catch (e) {
      throw Exception('Failed to get user profile: ${_formatDioError(e)}');
    }
  }
}
