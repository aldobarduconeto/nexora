import 'package:flutter/material.dart';

/// Tokens de cor estáticos (tema escuro). Prefira `Theme.of(context).colorScheme`
/// em widgets novos; estes valores acompanham a paleta neutra de [AppTheme].
abstract final class AppColors {
  // Backgrounds
  static const Color background = Color(0xFF0C0C0E);
  static const Color surface = Color(0xFF141417);
  static const Color surfaceSecondary = Color(0xFF1B1B1F);
  static const Color surfaceElevated = Color(0xFF222227);

  // Brand
  static const Color primary = Color(0xFF00DC82);
  static const Color primaryHover = Color(0xFF33E39B);
  static const Color primaryDark = Color(0xFF00A862);
  static const Color accent = Color(0xFF3B82F6);

  // Text
  static const Color textPrimary = Color(0xFFEDEDEF);
  static const Color textSecondary = Color(0xFFA1A1AA);
  static const Color textMuted = Color(0xFF71717A);
  static const Color textOnPrimary = Color(0xFF0B0B0C);

  // Borders and dividers
  static const Color border = Color(0xFF26262C);
  static const Color divider = Color(0xFF1F1F23);
  static const Color borderFocused = Color(0xFF00DC82);

  // Status
  static const Color success = Color(0xFF22C55E);
  static const Color warning = Color(0xFFF59E0B);
  static const Color error = Color(0xFFEF4444);
  static const Color info = Color(0xFF3B82F6);

  // Chat
  static const Color messageSent = Color(0xFF00A862);
  static const Color messageReceived = Color(0xFF1B1B1F);
  static const Color online = Color(0xFF22C55E);
  static const Color offline = Color(0xFF71717A);
  static const Color typingIndicator = Color(0xFF3B82F6);

  // Security and privacy
  static const Color encrypted = Color(0xFF22C55E);
  static const Color anonymous = Color(0xFF8B5CF6);

  // Overlays
  static const Color overlay = Color(0x99000000);
  static const Color scrim = Color(0xCC0C0C0E);

  // Utility
  static const Color transparent = Colors.transparent;
  static const Color white = Color(0xFFFFFFFF);
  static const Color black = Color(0xFF000000);
}
