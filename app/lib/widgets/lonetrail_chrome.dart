import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// 孤星标志性四色光谱细条（深红 → 宇航橙 → 暖金 → 星青）
class LoneTrailSpectrumBar extends StatelessWidget {
  final double height;

  const LoneTrailSpectrumBar({super.key, this.height = 2.5});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      width: double.infinity,
      child: Row(
        children: const [
          Expanded(
            flex: 22,
            child: ColoredBox(color: AppColors.loneCrimson),
          ),
          Expanded(
            flex: 28,
            child: ColoredBox(color: AppColors.loneOrange),
          ),
          Expanded(
            flex: 26,
            child: ColoredBox(color: AppColors.loneGold),
          ),
          Expanded(
            flex: 24,
            child: ColoredBox(color: AppColors.loneAstralCyan),
          ),
        ],
      ),
    );
  }
}

/// 发光星环徽标（双同心星环 + 倾斜椭圆轨道 + 柔和蓝白辉光）
class OrbitalRingLogo extends StatelessWidget {
  final double size;

  const OrbitalRingLogo({super.key, this.size = 44});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _OrbitalRingLogoPainter(),
      ),
    );
  }
}

class _OrbitalRingLogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.shortestSide * 0.30;

    // 1. 柔和星青径向光晕
    final glowPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          AppColors.loneAstralCyan.withValues(alpha: 0.42),
          AppColors.loneAstralCyan.withValues(alpha: 0.12),
          Colors.transparent,
        ],
        stops: const [0.0, 0.55, 1.0],
      ).createShader(Rect.fromCircle(center: center, radius: size.shortestSide * 0.56));
    canvas.drawCircle(center, size.shortestSide * 0.56, glowPaint);

    // 2. 外层极细辅助星环
    final outerThinPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.38)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;
    canvas.drawCircle(center, radius * 1.32, outerThinPaint);

    // 3. 核心发光白环（带轻微模糊发光层）
    final coreGlowPaint = Paint()
      ..color = AppColors.loneAstralCyan.withValues(alpha: 0.55)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4.0
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4.0);
    canvas.drawCircle(center, radius, coreGlowPaint);

    final coreRingPaint = Paint()
      ..color = const Color(0xFFF3F8FC)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2;
    canvas.drawCircle(center, radius, coreRingPaint);

    // 4. 倾斜椭圆行星轨道环
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(-math.pi / 5.2);
    final orbitRect = Rect.fromCenter(
      center: Offset.zero,
      width: size.shortestSide * 0.94,
      height: size.shortestSide * 0.30,
    );

    final orbitGlowPaint = Paint()
      ..color = AppColors.loneAstralCyan.withValues(alpha: 0.45)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.2
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3.0);
    canvas.drawOval(orbitRect, orbitGlowPaint);

    final orbitPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.94)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8;
    canvas.drawOval(orbitRect, orbitPaint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// 侧边栏顶部 `AETHER / TERMINAL` 轨道铭牌头
///
/// 包含：柔和径向蓝灰金属渐变、右上角 `Pioneer Project ::` 极细标签、
/// 左侧发光星环 Logo、AETHER 主标题 + 底层暗嵌 TERMINAL、以及底部四色光谱细条。
class AetherTerminalHeader extends StatelessWidget {
  final bool collapsed;
  final VoidCallback? onToggleCollapse;

  const AetherTerminalHeader({
    super.key,
    this.collapsed = false,
    this.onToggleCollapse,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        gradient: RadialGradient(
          center: collapsed
              ? const Alignment(0, -0.1)
              : const Alignment(-0.72, -0.15),
          radius: 1.15,
          colors: const [
            Color(0xFF283746),
            Color(0xFF171B22),
            Color(0xFF11141A),
          ],
          stops: const [0.0, 0.55, 1.0],
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (collapsed)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 14),
              child: Column(
                children: [
                  GestureDetector(
                    onTap: onToggleCollapse,
                    child: const Tooltip(
                      message: '展开侧边栏',
                      child: OrbitalRingLogo(size: 42),
                    ),
                  ),
                ],
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 12, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // 右上角微缩坐标与折叠按钮
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Text(
                        'Pioneer Project ::',
                        style: TextStyle(
                          fontSize: 9.5,
                          fontFamily: 'DM Mono',
                          letterSpacing: 0.6,
                          color: AppColors.loneIvory.withValues(alpha: 0.48),
                        ),
                      ),
                      if (onToggleCollapse != null) ...[
                        const SizedBox(width: 6),
                        InkWell(
                          onTap: onToggleCollapse,
                          borderRadius: BorderRadius.circular(4),
                          child: Tooltip(
                            message: '收起侧边栏',
                            child: Padding(
                              padding: const EdgeInsets.all(2),
                              child: Icon(
                                Icons.remove_circle_outline_rounded,
                                size: 14,
                                color:
                                    AppColors.loneIvory.withValues(alpha: 0.45),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      const OrbitalRingLogo(size: 48),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Text(
                              'AETHER',
                              maxLines: 1,
                              overflow: TextOverflow.clip,
                              style: TextStyle(
                                fontSize: 21,
                                height: 1.02,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 2.0,
                                color: AppColors.loneIvory,
                              ),
                            ),
                            const SizedBox(height: 1),
                            Text(
                              'TERMINAL',
                              maxLines: 1,
                              overflow: TextOverflow.clip,
                              style: TextStyle(
                                fontSize: 16,
                                height: 1.0,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 1.6,
                                color: Colors.white.withValues(alpha: 0.22),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          const LoneTrailSpectrumBar(height: 2.5),
        ],
      ),
    );
  }
}

/// 主界面深空同心星轨与 `+` 十字校准刻度背景
class OrbitalGridBackground extends StatelessWidget {
  const OrbitalGridBackground({super.key});

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: CustomPaint(
        painter: _OrbitalGridPainter(),
        size: Size.infinite,
      ),
    );
  }
}

class _OrbitalGridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    // 微妙深空径向底光（暖炭黑 + 极淡星青微光）
    final bgRect = Offset.zero & size;
    final bgPaint = Paint()
      ..shader = RadialGradient(
        center: const Alignment(0.15, -0.35),
        radius: 1.05,
        colors: [
          const Color(0xFF1A2029).withValues(alpha: 0.65),
          AppColors.loneObsidian,
        ],
      ).createShader(bgRect);
    canvas.drawRect(bgRect, bgPaint);

    // 极细同心星轨弧线
    final arcCenter = Offset(size.width * 0.56, size.height * 0.28);
    final arcPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.04)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;

    for (final factor in const [0.24, 0.42, 0.62, 0.84]) {
      canvas.drawCircle(arcCenter, size.shortestSide * factor, arcPaint);
    }

    // 四角与中线 `+` 十字校准准星
    final crossPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.14)
      ..strokeWidth = 1.0;
    const arm = 5.0;
    final points = <Offset>[
      const Offset(24, 24),
      Offset(size.width - 24, 24),
      Offset(24, size.height * 0.5),
      Offset(size.width - 24, size.height * 0.5),
      Offset(24, size.height - 24),
      Offset(size.width - 24, size.height - 24),
    ];
    for (final p in points) {
      canvas.drawLine(Offset(p.dx - arm, p.dy), Offset(p.dx + arm, p.dy), crossPaint);
      canvas.drawLine(Offset(p.dx, p.dy - arm), Offset(p.dx, p.dy + arm), crossPaint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// 45° 切角按钮（孤星方案 1 标志性宇航橙 PLAY / 线框 INFO 按钮）
class LoneTrailChamferButton extends StatefulWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final bool filled;

  const LoneTrailChamferButton({
    super.key,
    required this.label,
    this.icon,
    this.onPressed,
    this.filled = true,
  });

  @override
  State<LoneTrailChamferButton> createState() => _LoneTrailChamferButtonState();
}

class _LoneTrailChamferButtonState extends State<LoneTrailChamferButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final fillColor = _hovered
        ? const Color(0xFFF46B38)
        : AppColors.loneOrange;
    final outlineBg = _hovered
        ? Colors.white.withValues(alpha: 0.10)
        : AppColors.loneObsidian.withValues(alpha: 0.65);

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: widget.onPressed,
        child: CustomPaint(
          painter: _ChamferBorderPainter(
            cut: 9,
            fillColor: widget.filled ? fillColor : outlineBg,
            borderColor: widget.filled
                ? Colors.transparent
                : Colors.white.withValues(alpha: _hovered ? 0.65 : 0.35),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (widget.icon != null) ...[
                  Icon(
                    widget.icon,
                    size: 16,
                    color: AppColors.loneIvory,
                  ),
                  const SizedBox(width: 6),
                ],
                Text(
                  widget.label,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.2,
                    color: AppColors.loneIvory,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ChamferBorderPainter extends CustomPainter {
  final double cut;
  final Color fillColor;
  final Color borderColor;

  _ChamferBorderPainter({
    required this.cut,
    required this.fillColor,
    required this.borderColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(cut, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width, size.height - cut)
      ..lineTo(size.width - cut, size.height)
      ..lineTo(0, size.height)
      ..lineTo(0, cut)
      ..close();

    canvas.drawPath(path, Paint()..color = fillColor);

    if (borderColor.a > 0) {
      canvas.drawPath(
        path,
        Paint()
          ..color = borderColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.1,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _ChamferBorderPainter oldDelegate) =>
      oldDelegate.fillColor != fillColor ||
      oldDelegate.borderColor != borderColor ||
      oldDelegate.cut != cut;
}
