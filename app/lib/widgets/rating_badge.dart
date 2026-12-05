import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// 海报右上角的复古黄铜金评分角标（孤星方案 1 风格）。
///
/// 评分无效（<= 0）时返回 [SizedBox.shrink]，不占位也不留空框。
class RatingBadge extends StatelessWidget {
  /// 评分值，通常为 Emby 的 CommunityRating（0–10）
  final double rating;

  /// 小数位数，默认 1 位（如 8.7）
  final int decimals;

  const RatingBadge({
    super.key,
    required this.rating,
    this.decimals = 1,
  });

  @override
  Widget build(BuildContext context) {
    if (rating <= 0) return const SizedBox.shrink();

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: BoxDecoration(
        color: AppColors.loneGold,
        borderRadius: BorderRadius.circular(3),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.45),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Text(
        rating.toStringAsFixed(decimals),
        style: const TextStyle(
          color: AppColors.loneObsidian,
          fontSize: 10.5,
          fontWeight: FontWeight.w800,
          fontFamily: 'DM Mono',
          height: 1.0,
        ),
      ),
    );
  }
}
