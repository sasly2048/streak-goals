import 'package:flutter/material.dart';
import 'package:streak/app/theme/app_tokens.dart';

const goalGreens = [
  Color(0xFF9BE9A8),
  Color(0xFF40C463),
  Color(0xFF30A14E),
  Color(0xFF216E39),
];

/// 0 for nothing done, then 1 to 4: more done, darker green.
int goalLevel(num done, num total) =>
    done <= 0 || total <= 0 ? 0 : (done / total * 4).ceil().clamp(1, 4);

Color goalShade(BuildContext context, num done, num total) {
  final level = goalLevel(done, total);
  return level == 0
      ? context.colors.surfaceContainerHighest
      : goalGreens[level - 1];
}
