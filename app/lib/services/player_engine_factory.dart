import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';

import 'mpv_engine.dart';
import 'native_engine.dart' as native;
import 'player_engine.dart';
import 'settings_service.dart';

/// 播放器引擎工厂
///
/// 根据用户设置与当前平台创建对应的播放引擎实例。
/// 移动端（iOS / Android）始终使用 media_kit (libmpv) 以保障 MKV 硬解可用，
/// 桌面端支持切换原生 C++ FFI 并在不可用时自动回退到 media_kit。
class PlayerEngineFactory {
  static PlayerEngine create(
    PlayerEngineType type, {
    bool enableHardwareAcceleration = true,
    double subtitleScale = 1.0,
  }) {
    final isMobile = !kIsWeb && (Platform.isIOS || Platform.isAndroid);
    if (isMobile || type == PlayerEngineType.mediaKit) {
      return MpvEngine(
        enableHardwareAcceleration: enableHardwareAcceleration,
        subtitleScale: subtitleScale,
      );
    }

    try {
      return native.NativeFfiEngine();
    } catch (e) {
      debugPrint(
        '[PlayerEngineFactory] Native engine unavailable, '
        'falling back to media_kit: $e',
      );
      return MpvEngine(
        enableHardwareAcceleration: enableHardwareAcceleration,
        subtitleScale: subtitleScale,
      );
    }
  }

  /// 创建默认引擎（media_kit）
  static PlayerEngine createDefault() => MpvEngine();
}
