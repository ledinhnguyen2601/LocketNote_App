import 'package:flutter/material.dart';
import '../theme/app_colors.dart';

class GradientBackground extends StatelessWidget {
  final Widget child;

  const GradientBackground({
    super.key,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return RepaintBoundary(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: isDark ? AppColors.darkBgBase : AppColors.lightBgBase,
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Top-Right Blob
            Positioned(
              top: -80,
              right: -80,
              width: 320,
              height: 320,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: isDark
                        ? [AppColors.darkBlob1, Colors.transparent]
                        : [AppColors.lightBlob1.withValues(alpha: 0.45), Colors.transparent],
                  ),
                ),
              ),
            ),
            // Center-Left Blob
            Positioned(
              top: 220,
              left: -100,
              width: 360,
              height: 360,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: isDark
                        ? [AppColors.darkBlob2, Colors.transparent]
                        : [AppColors.lightBlob2.withValues(alpha: 0.40), Colors.transparent],
                  ),
                ),
              ),
            ),
            // Bottom-Right Blob
            Positioned(
              bottom: -60,
              right: -60,
              width: 340,
              height: 340,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: isDark
                        ? [AppColors.darkBlob3, Colors.transparent]
                        : [AppColors.lightBlob3.withValues(alpha: 0.35), Colors.transparent],
                  ),
                ),
              ),
            ),
            // Foreground Content
            child,
          ],
        ),
      ),
    );
  }
}
