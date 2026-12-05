import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';

/// 桌面窗口全屏控制服务（Windows 原生无边框全屏 MethodChannel）。
///
/// 在移动端或未实现该通道的平台上静默返回 false，不影响正常播放。
class WindowFullscreenService {
  WindowFullscreenService._();

  static const MethodChannel _channel = MethodChannel('com.aether/window');

  static bool get isSupported => !kIsWeb && Platform.isWindows;

  /// 切换窗口全屏状态，返回切换后的全屏状态。
  static Future<bool> toggleFullscreen() async {
    if (!isSupported) return false;
    try {
      final result = await _channel.invokeMethod<bool>('toggleFullscreen');
      return result ?? false;
    } catch (_) {
      return false;
    }
  }

  /// 显式设置全屏状态，返回最终状态。
  static Future<bool> setFullscreen(bool fullscreen) async {
    if (!isSupported) return false;
    try {
      final result =
          await _channel.invokeMethod<bool>('setFullscreen', fullscreen);
      return result ?? false;
    } catch (_) {
      return false;
    }
  }

  /// 查询当前是否处于全屏状态。
  static Future<bool> isFullscreen() async {
    if (!isSupported) return false;
    try {
      final result = await _channel.invokeMethod<bool>('isFullscreen');
      return result ?? false;
    } catch (_) {
      return false;
    }
  }
}
