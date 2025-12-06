import 'package:flutter/material.dart';
import '../constants/app_colors.dart';

extension ThemeUtils on BuildContext {
  /// Get theme-aware background color
  Color get themeBackground {
    final brightness = Theme.of(this).brightness;
    return brightness == Brightness.dark 
        ? AppColors.darkBackground 
        : AppColors.background;
  }

  /// Get theme-aware surface color
  Color get themeSurface {
    final brightness = Theme.of(this).brightness;
    return brightness == Brightness.dark 
        ? AppColors.darkSurface 
        : AppColors.surface;
  }

  /// Get theme-aware card background color
  Color get themeCardBackground {
    final brightness = Theme.of(this).brightness;
    return brightness == Brightness.dark 
        ? AppColors.darkCardBackground 
        : AppColors.cardBackground;
  }

  /// Get theme-aware text primary color
  Color get themeTextPrimary {
    final brightness = Theme.of(this).brightness;
    return brightness == Brightness.dark 
        ? AppColors.darkTextPrimary 
        : AppColors.textPrimary;
  }

  /// Get theme-aware text secondary color
  Color get themeTextSecondary {
    final brightness = Theme.of(this).brightness;
    return brightness == Brightness.dark 
        ? AppColors.darkTextSecondary 
        : AppColors.textSecondary;
  }

  /// Get theme-aware text hint color
  Color get themeTextHint {
    final brightness = Theme.of(this).brightness;
    return brightness == Brightness.dark 
        ? AppColors.darkTextHint 
        : AppColors.textHint;
  }

  /// Get theme-aware border color
  Color get themeBorder {
    final brightness = Theme.of(this).brightness;
    return brightness == Brightness.dark 
        ? AppColors.darkBorder 
        : AppColors.border;
  }

  /// Get theme-aware divider color
  Color get themeDivider {
    final brightness = Theme.of(this).brightness;
    return brightness == Brightness.dark 
        ? AppColors.darkDivider 
        : AppColors.divider;
  }

  /// Check if dark mode is active
  bool get isDarkMode {
    return Theme.of(this).brightness == Brightness.dark;
  }
}

