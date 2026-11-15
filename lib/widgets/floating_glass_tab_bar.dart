import 'dart:ui';
import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import '../theme/glass_theme.dart';
import '../theme/text_styles.dart';

class FloatingGlassTabBar extends StatelessWidget {
  final int currentIndex;
  final ValueChanged<int> onTabSelected;
  final VoidCallback onCameraTap;
  final int pendingDeleteRequestsCount;

  const FloatingGlassTabBar({
    super.key,
    required this.currentIndex,
    required this.onTabSelected,
    required this.onCameraTap,
    this.pendingDeleteRequestsCount = 0,
  });

  @override
  Widget build(BuildContext context) {
    final glassTheme = Theme.of(context).extension<GlassTheme>() ?? GlassTheme.light;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: SizedBox(
          width: 350,
          height: 76,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.bottomCenter,
            children: [
              // Glass bar body
              RepaintBoundary(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(32),
                  child: BackdropFilter(
                    filter: ImageFilter.blur(
                      sigmaX: glassTheme.blurSigma,
                      sigmaY: glassTheme.blurSigma,
                    ),
                    child: Container(
                      height: 68,
                      decoration: BoxDecoration(
                        color: glassTheme.fillColor.withValues(alpha: isDark ? 0.35 : 0.65),
                        borderRadius: BorderRadius.circular(32),
                        border: Border.all(
                          width: 1,
                          color: glassTheme.borderColorStart.withValues(alpha: 0.5),
                        ),
                        boxShadow: glassTheme.shadows,
                      ),
                      child: Row(
                        children: [
                          // Tab 0: Hôm nay
                          Expanded(
                            child: _buildTabItem(
                              index: 0,
                              icon: Icons.today_rounded,
                              label: 'Hôm nay',
                              isDark: isDark,
                            ),
                          ),
                          // Tab 1: Danh sách
                          Expanded(
                            child: _buildTabItem(
                              index: 1,
                              icon: Icons.format_list_bulleted_rounded,
                              label: 'Danh sách',
                              isDark: isDark,
                            ),
                          ),
                          // Center placeholder for camera button
                          const SizedBox(width: 64),
                          // Tab 2: Tổng kết
                          Expanded(
                            child: _buildTabItem(
                              index: 2,
                              icon: Icons.pie_chart_outline_rounded,
                              label: 'Tổng kết',
                              isDark: isDark,
                            ),
                          ),
                          // Tab 3: Nhóm (G12.1)
                          Expanded(
                            child: _buildTabItem(
                              index: 3,
                              icon: Icons.group_rounded,
                              label: 'Nhóm',
                              isDark: isDark,
                              badgeCount: pendingDeleteRequestsCount,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),

              // Center Chụp button (64px circular, slightly raised)
              Positioned(
                bottom: 8,
                child: GestureDetector(
                  onTap: onCameraTap,
                  child: Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: AppColors.accentGradient,
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.gradientEnd.withValues(alpha: 0.4),
                          offset: const Offset(0, 8),
                          blurRadius: 20,
                        ),
                      ],
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.8),
                        width: 2,
                      ),
                    ),
                    child: const Icon(
                      Icons.camera_alt_rounded,
                      color: Colors.white,
                      size: 28,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTabItem({
    required int index,
    required IconData icon,
    required String label,
    required bool isDark,
    int badgeCount = 0,
  }) {
    final isSelected = currentIndex == index;
    final activeColor = isDark ? AppColors.darkAccent : AppColors.lightAccent;
    final inactiveColor = isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => onTabSelected(index),
        child: SizedBox(
          height: 68,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Stack(
                clipBehavior: Clip.none,
                alignment: Alignment.center,
                children: [
                  Icon(
                    icon,
                    size: 22,
                    color: isSelected ? activeColor : inactiveColor,
                  ),
                  if (badgeCount > 0)
                    Positioned(
                      top: -4,
                      right: -10,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                        constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
                        decoration: BoxDecoration(
                          color: isDark ? AppColors.darkDanger : AppColors.lightDanger,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: isDark ? const Color(0xFF0B1020) : Colors.white,
                            width: 1.2,
                          ),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          badgeCount > 99 ? '99+' : '$badgeCount',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 9,
                            fontWeight: FontWeight.bold,
                            height: 1,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 3),
              Text(
                label,
                style: AppTextStyles.overline.copyWith(
                  fontSize: 10,
                  color: isSelected ? activeColor : inactiveColor,
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                  letterSpacing: 0,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
