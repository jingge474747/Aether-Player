import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show debugPrint, kIsWeb;
import 'package:media_kit/media_kit.dart' as mk;
import 'package:media_kit_video/media_kit_video.dart';

import 'error_logger.dart';
import 'player_engine.dart';

/// 基于 media_kit (libmpv) 的播放器引擎实现。
///
/// 针对 MKV 直放与 iOS / Android / Windows 跨平台场景做了专门调优：
/// - iOS: VideoToolbox 硬件解码、移动端安全内存缓存上限（防止 Jetsam OOM）
/// - 全平台: 高码率 MKV 预缓存、HTTP 302 / 断流自动重连、TLS 兼容、
///   HDR10 色调映射、MKV 内嵌 ASS/SRT/PGS 字幕字体与多声道安全混音。
class MpvEngine implements PlayerEngine {
  late final mk.Player _player;
  late final VideoController _videoController;
  late final Future<void> _configReady;

  // ── 流控制器 ──────────────────────────────────────────────────
  final StreamController<PlayerState> _stateController =
      StreamController<PlayerState>.broadcast();
  final StreamController<Duration> _positionController =
      StreamController<Duration>.broadcast();
  final StreamController<Duration> _durationController =
      StreamController<Duration>.broadcast();
  final StreamController<bool> _bufferingController =
      StreamController<bool>.broadcast();
  final StreamController<void> _completionController =
      StreamController<void>.broadcast();
  final StreamController<void> _tracksController =
      StreamController<void>.broadcast();
  final StreamController<String> _errorController =
      StreamController<String>.broadcast();

  // ── 缓存状态 ──────────────────────────────────────────────────
  PlayerState _currentState = PlayerState.idle;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  bool _isBuffering = false;
  double _volume = 1.0;
  double _playbackSpeed = 1.0;
  List<TrackInfo> _audioTracks = [];
  List<TrackInfo> _subtitleTracks = [];
  int _currentAudioTrackIndex = -1;
  int _currentSubtitleTrackIndex = -1;

  final List<StreamSubscription> _subscriptions = [];

  static final RegExp _apiKeyPattern = RegExp(
    r'([?&](?:api_key|ApiKey)=)[^&\s]+',
    caseSensitive: false,
  );

  static String _redactUrl(String text) =>
      text.replaceAllMapped(_apiKeyPattern, (m) => '${m.group(1)}***');

  // ── 构造 ──────────────────────────────────────────────────────

  mk.Player get videoPlayer => _player;

  VideoController get videoController => _videoController;

  MpvEngine({
    bool enableHardwareAcceleration = true,
    double subtitleScale = 1.0,
  }) {
    mk.MediaKit.ensureInitialized();

    final isMobile = !kIsWeb && (Platform.isIOS || Platform.isAndroid);
    final bufferSizeBytes = isMobile ? 48 * 1024 * 1024 : 96 * 1024 * 1024;

    _player = mk.Player(
      configuration: mk.PlayerConfiguration(
        bufferSize: bufferSizeBytes,
        logLevel: mk.MPVLogLevel.warn,
      ),
    );

    _videoController = VideoController(
      _player,
      configuration: VideoControllerConfiguration(
        enableHardwareAcceleration: enableHardwareAcceleration,
      ),
    );

    // 必须在 open() 前完成全部原生属性配置，避免与流打开产生竞态
    _configReady = _configureNativeMpv(
      enableHardwareAcceleration: enableHardwareAcceleration,
      subtitleScale: subtitleScale,
      isMobile: isMobile,
    );

    _subscriptions.add(_player.stream.playing.listen((playing) {
      _updateState(playing: playing);
    }));

    _subscriptions.add(_player.stream.completed.listen((completed) {
      if (completed) {
        _completionController.add(null);
        _currentState = PlayerState.stopped;
        _stateController.add(_currentState);
      }
    }));

    _subscriptions.add(_player.stream.position.listen((pos) {
      _position = pos;
      _positionController.add(pos);
    }));

    _subscriptions.add(_player.stream.duration.listen((dur) {
      _duration = dur;
      _durationController.add(dur);
    }));

    _subscriptions.add(_player.stream.buffering.listen((buffering) {
      _isBuffering = buffering;
      _bufferingController.add(buffering);
      _updateState(buffering: buffering);
    }));

    _subscriptions.add(_player.stream.volume.listen((vol) {
      _volume = vol / 100.0;
    }));

    _subscriptions.add(_player.stream.rate.listen((rate) {
      _playbackSpeed = rate;
    }));

    _subscriptions.add(_player.stream.tracks.listen((tracks) {
      _updateTracks(tracks);
    }));

    _subscriptions.add(_player.stream.track.listen((track) {
      _updateCurrentTrackIndices(track);
    }));

    _subscriptions.add(_player.stream.log.listen((log) {
      final level = log.level.toLowerCase();
      final msg = _redactUrl('[${log.prefix}] ${log.text.trim()}');
      if (level == 'error' || level == 'fatal' || level == 'warn') {
        unawaited(ErrorLogger.log('mpv:$level', msg));
      }
    }));

    _subscriptions.add(_player.stream.error.listen((message) {
      final trimmed = _redactUrl(message.trim());
      if (trimmed.isEmpty) return;
      debugPrint('[MpvEngine] mpv error: $trimmed');
      unawaited(ErrorLogger.log('mpv:error', trimmed));
      _currentState = PlayerState.error;
      _stateController.add(_currentState);
      _errorController.add(trimmed);
    }));
  }

  Future<void> _configureNativeMpv({
    required bool enableHardwareAcceleration,
    required double subtitleScale,
    required bool isMobile,
  }) async {
    final platform = _player.platform;
    if (platform is! mk.NativePlayer) return;

    Future<void> setProp(String key, String value) async {
      try {
        await platform.setProperty(key, value);
      } catch (e) {
        debugPrint('[MpvEngine] setProperty($key=$value) skipped: $e');
      }
    }

    // 1. 硬件解码（iOS VideoToolbox / Android MediaCodec / Windows D3D11）
    await setProp('hwdec', enableHardwareAcceleration ? 'auto-safe' : 'no');

    // 2. MKV 流媒体预缓存与平滑 seek
    await setProp('cache', 'yes');
    await setProp('force-seekable', 'yes');
    await setProp('demuxer-max-bytes', isMobile ? '80MiB' : '150MiB');
    await setProp('demuxer-max-back-bytes', isMobile ? '24MiB' : '50MiB');
    await setProp('demuxer-readahead-secs', '60');
    await setProp('cache-pause-wait', '1');

    // 3. 网络与 TLS 兼容（修复 Windows libmpv 缺 CA 证书包 / 自签 NAS HTTPS 卡 0% 问题）
    await setProp('tls-verify', 'no');
    await setProp('user-agent', 'Aether/1.0.0');
    await setProp('network-timeout', '30');
    await setProp(
      'stream-lavf-o',
      'reconnect=1,reconnect_streamed=1,reconnect_delay_max=5',
    );

    // 4. MKV 多声道音轨（DTS / TrueHD / AC3 / EAC3）安全下混
    await setProp('audio-channels', 'auto-safe');

    // 5. MKV 内嵌 ASS / SSA / SRT / PGS 字幕渲染
    await setProp('embeddedfonts', 'yes');
    await setProp('sub-auto', 'fuzzy');
    await setProp('sub-scale', subtitleScale.clamp(0.5, 2.5).toStringAsFixed(2));

    // 6. HDR10 色调映射保护
    await setProp('tone-mapping', 'hable');
    await setProp('hdr-compute-peak', 'no');
  }

  // ── 内部辅助方法 ──────────────────────────────────────────────

  void _updateState({bool? playing, bool? buffering}) {
    final isPlaying = playing ?? _player.state.playing;
    final isBufferingValue = buffering ?? _player.state.buffering;

    if (isBufferingValue) {
      _currentState = PlayerState.buffering;
    } else if (isPlaying) {
      _currentState = PlayerState.playing;
    } else if (_currentState == PlayerState.playing ||
        _currentState == PlayerState.buffering) {
      _currentState = PlayerState.paused;
    }
    _stateController.add(_currentState);
  }

  void _updateTracks(mk.Tracks tracks) {
    final realAudio = tracks.audio
        .where((t) => t.id != 'auto' && t.id != 'no')
        .toList();
    _audioTracks = realAudio.asMap().entries.map((entry) {
      final track = entry.value;
      return TrackInfo(
        index: entry.key,
        language: track.language ?? '',
        title: track.title ?? '',
        codec: track.codec ?? '',
        type: 'audio',
      );
    }).toList();

    final realSubtitle = tracks.subtitle
        .where((t) => t.id != 'auto' && t.id != 'no')
        .toList();
    _subtitleTracks = realSubtitle.asMap().entries.map((entry) {
      final track = entry.value;
      return TrackInfo(
        index: entry.key,
        language: track.language ?? '',
        title: track.title ?? '',
        codec: track.codec ?? '',
        type: 'subtitle',
      );
    }).toList();

    _tracksController.add(null);
  }

  void _updateCurrentTrackIndices(mk.Track track) {
    final realAudio = _player.state.tracks.audio
        .where((t) => t.id != 'auto' && t.id != 'no')
        .toList();
    final currentAudio = track.audio;
    if (currentAudio.id != 'auto' && currentAudio.id != 'no') {
      _currentAudioTrackIndex = realAudio.indexOf(currentAudio);
    } else {
      _currentAudioTrackIndex = -1;
    }

    final realSubtitle = _player.state.tracks.subtitle
        .where((t) => t.id != 'auto' && t.id != 'no')
        .toList();
    final currentSubtitle = track.subtitle;
    if (currentSubtitle.id == 'no') {
      _currentSubtitleTrackIndex = -1;
    } else if (currentSubtitle.id != 'auto') {
      final idx = realSubtitle.indexOf(currentSubtitle);
      if (idx >= 0) {
        _currentSubtitleTrackIndex = idx;
      } else if (_currentSubtitleTrackIndex != -2) {
        _currentSubtitleTrackIndex = -1;
      }
    }
  }

  // ── 状态流 ────────────────────────────────────────────────────

  @override
  Stream<PlayerState> get stateStream => _stateController.stream;

  @override
  Stream<Duration> get positionStream => _positionController.stream;

  @override
  Stream<Duration> get durationStream => _durationController.stream;

  @override
  Stream<bool> get bufferingStream => _bufferingController.stream;

  @override
  Stream<void> get completionStream => _completionController.stream;

  @override
  Stream<void> get tracksStream => _tracksController.stream;

  @override
  Stream<String> get errorStream => _errorController.stream;

  // ── 状态属性 ──────────────────────────────────────────────────

  @override
  PlayerState get currentState => _currentState;

  @override
  Duration get position => _position;

  @override
  Duration get duration => _duration;

  @override
  bool get isPlaying => _player.state.playing;

  @override
  bool get isBuffering => _isBuffering;

  @override
  Duration? get bufferedPosition => _player.state.buffer;

  @override
  double? get bufferingPercent => _player.state.bufferingPercentage;

  @override
  double get volume => _volume;

  @override
  double get playbackSpeed => _playbackSpeed;

  @override
  List<TrackInfo> get audioTracks => List.unmodifiable(_audioTracks);

  @override
  List<TrackInfo> get subtitleTracks => List.unmodifiable(_subtitleTracks);

  @override
  int get currentAudioTrackIndex => _currentAudioTrackIndex;

  @override
  int get currentSubtitleTrackIndex => _currentSubtitleTrackIndex;

  // ── 控制方法 ──────────────────────────────────────────────────

  @override
  Future<void> open(String url, {Map<String, String> headers = const {}}) async {
    _currentState = PlayerState.buffering;
    _stateController.add(_currentState);
    await _configReady;
    await _player.open(
      mk.Media(
        url,
        httpHeaders: headers.isEmpty ? null : headers,
      ),
      play: true,
    );
  }

  @override
  Future<void> play() async {
    await _player.play();
  }

  @override
  Future<void> pause() async {
    await _player.pause();
  }

  @override
  Future<void> togglePlay() async {
    await _player.playOrPause();
  }

  @override
  Future<void> seek(Duration position) async {
    await _player.seek(position);
  }

  @override
  Future<void> setVolume(double volume) async {
    _volume = volume.clamp(0.0, 1.0);
    await _player.setVolume(_volume * 100.0);
  }

  @override
  Future<void> setPlaybackSpeed(double speed) async {
    _playbackSpeed = speed;
    await _player.setRate(speed);
  }

  @override
  Future<void> setAudioTrack(int index) async {
    final realAudio = _player.state.tracks.audio
        .where((t) => t.id != 'auto' && t.id != 'no')
        .toList();
    if (index < 0 || index >= realAudio.length) return;
    await _player.setAudioTrack(realAudio[index]);
    _currentAudioTrackIndex = index;
  }

  @override
  Future<void> setSubtitleTrack(int index) async {
    if (index == -1) {
      await _player.setSubtitleTrack(mk.SubtitleTrack.no());
      _currentSubtitleTrackIndex = -1;
      return;
    }

    final realSubtitle = _player.state.tracks.subtitle
        .where((t) => t.id != 'auto' && t.id != 'no')
        .toList();
    if (index < 0 || index >= realSubtitle.length) return;
    await _player.setSubtitleTrack(realSubtitle[index]);
    _currentSubtitleTrackIndex = index;
  }

  @override
  Future<void> loadExternalSubtitle(
    String url, {
    String? title,
    String? language,
  }) async {
    await _player.setSubtitleTrack(
      mk.SubtitleTrack.uri(url, title: title, language: language),
    );
    _currentSubtitleTrackIndex = -2;
  }

  @override
  Future<void> stop() async {
    await _player.stop();
    _currentState = PlayerState.stopped;
    _stateController.add(_currentState);
    _position = Duration.zero;
    _duration = Duration.zero;
    _positionController.add(_position);
    _durationController.add(_duration);
  }

  @override
  Future<void> dispose() async {
    for (final sub in _subscriptions) {
      await sub.cancel();
    }
    _subscriptions.clear();

    await _stateController.close();
    await _positionController.close();
    await _durationController.close();
    await _bufferingController.close();
    await _completionController.close();
    await _tracksController.close();
    await _errorController.close();

    await _player.dispose();
  }
}
