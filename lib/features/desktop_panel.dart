import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// Keep the original layout coordinates (including map hit targets) while
/// scaling vector art and text together on large, wide windows.
class DesktopPanel extends StatelessWidget {
  const DesktopPanel({
    super.key,
    required this.designWidth,
    required this.child,
  });

  final double designWidth;
  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final scale = math
          .min(box.maxWidth / 1440, box.maxHeight / 800)
          .clamp(1.0, 1.65);
      final width = math.min(designWidth, box.maxWidth);
      return SizedBox(
        width: width * scale,
        height: box.maxHeight,
        child: FittedBox(
          child: SizedBox(
            width: width,
            height: box.maxHeight / scale,
            child: child,
          ),
        ),
      );
    },
  );
}
