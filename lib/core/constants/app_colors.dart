import 'package:flutter/material.dart';

class AppColors {
  // Clinical Tech Theme Colors
  
  // Primary: Cool blue (#1976D2) → trust, science, clarity
  static const Color primary = Color(0xFF1976D2);
  static const Color primaryDark = Color(0xFF1565C0);
  static const Color primaryLight = Color(0xFF42A5F5);

  // Secondary: Teal/green (#26A69A) → stability, "safe" status
  static const Color secondary = Color(0xFF26A69A);
  static const Color secondaryDark = Color(0xFF00695C);
  static const Color secondaryLight = Color(0xFF4DB6AC);

  // Status Colors
  static const Color success = Color(0xFF26A69A); // Teal for success
  static const Color warning = Color(0xFFFFA000); // Amber for warning
  static const Color error = Color(0xFFD32F2F); // Red for danger/alert
  static const Color info = Color(0xFF1976D2); // Cool blue for info

  // Device Status Colors
  static const Color statusOk = Color(0xFF26A69A); // Teal for online/safe
  static const Color statusWarning = Color(0xFFFFA000); // Amber for warning
  static const Color statusAlert = Color(0xFFD32F2F); // Red for alert
  static const Color statusService = Color(0xFF9C27B0); // Purple for service

  // Alert Severity Colors
  static const Color alertCritical = Color(0xFFD32F2F); // Red for critical
  static const Color alertWarning = Color(0xFFFFA000); // Amber for warning
  static const Color alertInfo = Color(0xFF1976D2); // Cool blue for info

  // Background Colors: Light grey/white (#F5F5F5) → clean & lab-like
  static const Color background = Color(0xFFF5F5F5);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color cardBackground = Color(0xFFFFFFFF);

  // Text Colors
  static const Color textPrimary = Color(0xFF212121);
  static const Color textSecondary = Color(0xFF757575);
  static const Color textHint = Color(0xFFBDBDBD);

  // Border Colors
  static const Color border = Color(0xFFE0E0E0);
  static const Color divider = Color(0xFFE0E0E0);

  // Health Index Colors
  static const Color healthGood = Color(0xFF26A69A); // Teal for good health
  static const Color healthFair = Color(0xFFFFA000); // Amber for fair health
  static const Color healthPoor = Color(0xFFD32F2F); // Red for poor health

  // Role Colors (for user management)
  static const Color roleOwner = Color(0xFFD32F2F); // Red for owner
  static const Color roleAdmin = Color(0xFFFFA000); // Amber for admin
  static const Color roleTech = Color(0xFF26A69A); // Teal for tech
  static const Color roleViewer = Color(0xFF757575); // Grey for viewer

  // Dark Theme Colors
  static const Color darkBackground = Color(0xFF121212);
  static const Color darkSurface = Color(0xFF1E1E1E);
  static const Color darkCardBackground = Color(0xFF2D2D2D);
  static const Color darkTextPrimary = Color(0xFFFFFFFF);
  static const Color darkTextSecondary = Color(0xFFB0B0B0);
  static const Color darkTextHint = Color(0xFF808080);
  static const Color darkBorder = Color(0xFF3A3A3A);
  static const Color darkDivider = Color(0xFF3A3A3A);
}
