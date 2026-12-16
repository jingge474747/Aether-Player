import 'package:aether/models/media_models.dart';
import 'package:aether/services/api_client.dart';
import 'package:aether/services/watch_history_service.dart';
import 'package:flutter_test/flutter_test.dart';

MediaItem _item({
  required String type,
  String name = '条目名',
  String seriesName = '',
  int indexNumber = 0,
  int parentIndexNumber = 0,
}) {
  return MediaItem(
    id: 'id-1',
    name: name,
    type: type,
    seriesName: seriesName,
    indexNumber: indexNumber,
    parentIndexNumber: parentIndexNumber,
  );
}

void main() {
  group('MediaItem.displayTitle', () {
    test('电影与剧集直接用 name', () {
      expect(_item(type: 'Movie', name: '星际穿越').displayTitle, '星际穿越');
      expect(_item(type: 'Series', name: '切尔诺贝利').displayTitle, '切尔诺贝利');
    });

    test('单集带上剧集名与集号，否则「第 3 集」无法辨认属于哪部剧', () {
      final ep = _item(
        type: 'Episode',
        name: '第 3 集',
        seriesName: '绝命毒师',
        parentIndexNumber: 1,
        indexNumber: 3,
      );
      expect(ep.displayTitle, '绝命毒师 - S01E03');
    });

    test('集号与季号补零到两位', () {
      final ep = _item(
        type: 'Episode',
        seriesName: '某剧',
        parentIndexNumber: 12,
        indexNumber: 7,
      );
      expect(ep.displayTitle, '某剧 - S12E07');
    });

    test('单集缺集号时只带剧集名', () {
      final ep = _item(type: 'Episode', name: 'OVA', seriesName: '某剧');
      expect(ep.displayTitle, '某剧');
    });

    test('单集缺剧集名时退回 name，不产出「 - S01E03」这种残缺标题', () {
      final ep = _item(
        type: 'Episode',
        name: '第 3 集',
        parentIndexNumber: 1,
        indexNumber: 3,
      );
      expect(ep.displayTitle, '第 3 集');
    });
  });

  group('ApiClient direct Emby URL helpers', () {
    setUp(() {
      ApiClient.setActiveSession(
        serverUrl: 'https://emby.example.com:8920/',
        token: 'tok-123',
      );
    });

    tearDown(ApiClient.clearActiveSession);

    test('normalizeServerUrl 清理尾部斜杠并补全协议', () {
      expect(
        ApiClient.normalizeServerUrl(' 192.168.1.10:8096/// '),
        'http://192.168.1.10:8096',
      );
      expect(
        ApiClient.normalizeServerUrl('https://emby.example.com/emby/'),
        'https://emby.example.com/emby',
      );
    });

    test('directImageUrl 直连 Emby 图片并携带 Quality / MaxWidth / api_key', () {
      final url = ApiClient.directImageUrl(
        'abc',
        serverUrl: 'https://emby.example.com:8920',
        token: 'tok-123',
        type: 'Backdrop',
        maxWidth: 800,
      );
      final uri = Uri.parse(url);
      expect(uri.origin, 'https://emby.example.com:8920');
      expect(uri.path, '/Items/abc/Images/Backdrop');
      expect(uri.queryParameters['MaxWidth'], '800');
      expect(uri.queryParameters['api_key'], 'tok-123');
    });

    test('imageProxyUrl 兼容旧签名并直连当前会话 Emby 服务器', () {
      final url = ApiClient.imageProxyUrl('abc');
      final uri = Uri.parse(url);
      expect(uri.origin, 'https://emby.example.com:8920');
      expect(uri.path, '/Items/abc/Images/Primary');
      expect(uri.queryParameters['api_key'], 'tok-123');
    });

    test('resolveEmbyUrl 补全相对直连 MKV 地址并附带 api_key，不重复拼接子路径', () {
      final resolved = ApiClient.resolveEmbyUrl(
        'http://192.168.1.10:8096/',
        '/Videos/42/stream.mkv?Static=true&MediaSourceId=ms1',
        token: 'tok-123',
      );
      final uri = Uri.parse(resolved);
      expect(uri.origin, 'http://192.168.1.10:8096');
      expect(uri.path, '/Videos/42/stream.mkv');
      expect(uri.queryParameters['Static'], 'true');
      expect(uri.queryParameters['api_key'], 'tok-123');

      final subpathResolved = ApiClient.resolveEmbyUrl(
        'https://emby.example.com/emby/',
        '/emby/videos/42/stream.mkv?Static=true',
        token: 'tok-123',
      );
      final subpathUri = Uri.parse(subpathResolved);
      expect(subpathUri.origin, 'https://emby.example.com');
      expect(subpathUri.path, '/emby/videos/42/stream.mkv');
      expect(subpathUri.queryParameters['api_key'], 'tok-123');
    });

    test('getTranscodeStreamUrl 与 getVideoStreamUrl 均透传 MediaSourceId 并走可拖动 HLS', () async {
      final api = ApiClient();
      final transcodeUrl = await api.getTranscodeStreamUrl(
        'item-99',
        maxBitrate: 10000000,
        maxHeight: 720,
        mediaSourceId: 'ms-4k-mkv',
        playSessionId: 'ps-1',
        serverUrl: 'https://emby.example.com:8920',
        token: 'tok-123',
      );
      final transcodeUri = Uri.parse(transcodeUrl);
      expect(transcodeUri.path, '/Videos/item-99/master.m3u8');
      expect(transcodeUri.queryParameters['MediaSourceId'], 'ms-4k-mkv');
      expect(transcodeUri.queryParameters['PlaySessionId'], 'ps-1');
      expect(transcodeUri.queryParameters['MaxHeight'], '720');
      expect(transcodeUri.queryParameters['MaxStreamingBitrate'], '10000000');

      final directUrl = await api.getVideoStreamUrl(
        serverUrl: 'https://emby.example.com:8920',
        token: 'tok-123',
        itemId: 'item-99',
        container: 'mkv',
        mediaSourceId: 'ms-4k-mkv',
      );
      final directUri = Uri.parse(directUrl);
      expect(directUri.path, '/Videos/item-99/stream.mkv');
      expect(directUri.queryParameters['MediaSourceId'], 'ms-4k-mkv');
      expect(directUri.queryParameters['Static'], 'true');
    });

    test('libraryImageUrl 优先用库自身封面，缺失时回退到库内条目剧照', () {
      final libWithCover = MediaFolder(
        id: 'lib-1',
        name: '电影库',
        collectionType: 'movies',
        primaryImageTag: 'tag-1',
      );
      final ownUrl = ApiClient.libraryImageUrl(libWithCover);
      expect(Uri.parse(ownUrl).path, '/Items/lib-1/Images/Primary');

      final libWithoutCover = MediaFolder(
        id: 'lib-2',
        name: '番剧综合',
        collectionType: '',
      );
      expect(libWithoutCover.itemType, 'Movie,Series,Video');
      final fallbackUrl = ApiClient.libraryImageUrl(
        libWithoutCover,
        fallbackItems: [
          MediaItem(
            id: 'ep-10',
            name: '第 1 话',
            type: 'Episode',
            parentBackdropItemId: 'series-88',
            parentBackdropImageTag: 'bd-tag',
          ),
        ],
      );
      expect(Uri.parse(fallbackUrl).path, '/Items/series-88/Images/Backdrop');
    });

    test('heroImageUrl 与 posterImageUrl 自动为单集回退所属剧集封面避免 404', () {
      final strmEpisode = MediaItem.fromJson({
        'Id': 'ep-1',
        'Name': '第 1 集',
        'Type': 'Episode',
        'SeriesId': 'ser-1',
        'SeriesPrimaryImageTag': 'ser-primary',
        'ParentBackdropItemId': 'ser-1',
        'ParentBackdropImageTags': ['ser-backdrop'],
      });
      final hero = ApiClient.heroImageUrl(strmEpisode);
      final poster = ApiClient.posterImageUrl(strmEpisode);
      expect(Uri.parse(hero).path, '/Items/ser-1/Images/Backdrop');
      expect(Uri.parse(poster).path, '/Items/ser-1/Images/Primary');
    });

    test('SearchResult 与 SearchHint 兼容整型 Id / ItemId 与完整 MediaItem 保留', () {
      final result = SearchResult.fromJson({
        'SearchHints': [
          {
            'ItemId': 12345,
            'Name': '星际穿越',
            'Type': 'Movie',
            'ProductionYear': 2014.0,
            'ImageTags': {'Primary': 'img-tag'},
          },
          'invalid-entry',
        ],
        'TotalRecordCount': 1,
      });
      expect(result.searchHints, hasLength(1));
      expect(result.searchHints.first.id, '12345');
      expect(result.searchHints.first.productionYear, 2014);
      expect(result.searchHints.first.hasImage, isTrue);

      final ep = MediaItem(
        id: 'ep-9',
        name: '第 9 集',
        type: 'Episode',
        seriesName: '绝命毒师',
        seriesId: 's-1',
        seasonId: 'sea-1',
        parentIndexNumber: 1,
        indexNumber: 9,
      );
      final hint = SearchHint.fromMediaItem(ep);
      expect(hint.name, '绝命毒师 - S01E09');
      expect(hint.toMediaItem().seriesId, 's-1');
    });

    test('WatchHistoryService 合并本地/续播/已看记录并按观看时间倒序去重', () {
      final t1 = DateTime.utc(2026, 12, 10, 10, 0);
      final t2 = DateTime.utc(2026, 12, 15, 12, 0);
      final t3 = DateTime.utc(2026, 12, 16, 18, 0);

      final localOld = MediaItem(
        id: 'm1',
        name: '老片',
        type: 'Movie',
        userData: UserData(playbackPositionTicks: 500000000, lastPlayedDate: t1),
      );
      final localNew = MediaItem(
        id: 'm2',
        name: '刚点开',
        type: 'Movie',
        userData: UserData(playbackPositionTicks: 100000000, lastPlayedDate: t3),
      );
      final serverM1 = MediaItem(
        id: 'm1',
        name: '老片',
        type: 'Movie',
        primaryImageTag: 'poster-1',
        userData: UserData(played: true, lastPlayedDate: t2),
      );

      final merged = WatchHistoryService.mergeHistory(
        localHistory: [localNew, localOld],
        resumeItems: const [],
        playedItems: [serverM1],
      );
      expect(merged.map((e) => e.id).toList(), ['m2', 'm1']);
      expect(merged[1].primaryImageTag, 'poster-1');
      expect(merged[1].userData?.played, isTrue);

      final entry = WatchHistoryEntry.fromMediaItem(
        serverM1,
        positionTicks: 300000000,
        durationTicks: 1000000000,
        played: false,
        lastPlayedAt: t3,
      );
      final restored = WatchHistoryEntry.fromJson(entry.toJson());
      expect(restored, isNotNull);
      expect(restored!.id, 'm1');
      expect(restored.positionTicks, 300000000);
      expect(restored.toMediaItem().effectiveProgress, closeTo(0.3, 0.001));
    });
  });
}
