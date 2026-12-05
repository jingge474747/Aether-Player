import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:media_kit/media_kit.dart';
import 'app.dart';
import 'i18n/strings.g.dart';
import 'providers/auth_provider.dart';
import 'providers/locale_provider.dart';
import 'providers/settings_provider.dart';
import 'services/error_logger.dart';
import 'services/settings_service.dart';
import 'services/storage_service.dart';

void main() async {
  // 捕获未处理的异步异常（如 google_fonts 加载失败）
  runZonedGuarded(
    () async {
      WidgetsFlutterBinding.ensureInitialized();

      // 提前初始化 media_kit（iOS / Android / Windows / macOS / Linux 播放器运行库）
      try {
        MediaKit.ensureInitialized();
      } catch (e, s) {
        debugPrint('[main] MediaKit.ensureInitialized warning: $e');
        unawaited(ErrorLogger.log('MediaKitInit', e, s));
      }

      // 初始化错误日志（须在 presentError 恢复前完成）
      await ErrorLogger.init();

      // 设置 Flutter 错误处理
      FlutterError.onError = (details) {
        FlutterError.presentError(details);
        ErrorLogger.log('FlutterError', details.exception, details.stack);
      };

      // 恢复持久化的用户设置。
      // 必须在 runApp 之前完成并作为初始值注入，否则会先渲染默认值再跳变。
      final savedEngine = await SettingsService().getPlayerEngine();
      final savedLocaleTag = await StorageService().getLocale();
      final savedLocale = savedLocaleTag == null
          ? null
          : AppLocale.values
              .where((l) => l.languageTag == savedLocaleTag)
              .firstOrNull;

      if (savedLocale != null) {
        LocaleSettings.setLocale(savedLocale);
      } else {
        LocaleSettings.useDeviceLocale();
      }

      // 配置 google_fonts — 启用运行时获取
      GoogleFonts.config.allowRuntimeFetching = true;

      runApp(
        TranslationProvider(
          child: ProviderScope(
            overrides: [
              playerEngineProvider.overrideWith(
                (ref) => PlayerEngineNotifier(
                  ref.read(settingsServiceProvider),
                  initial: savedEngine,
                ),
              ),
              localeProvider.overrideWith(
                (ref) => LocaleNotifier(
                  ref.read(storageServiceProvider),
                  initial: savedLocale ?? LocaleSettings.currentLocale,
                ),
              ),
            ],
            child: const AetherApp(),
          ),
        ),
      );
    },
    (error, stackTrace) {
      // 落盘而非仅 debugPrint：release 构建下控制台输出无人观察
      ErrorLogger.log('ZoneError', error, stackTrace);
    },
  );
}
