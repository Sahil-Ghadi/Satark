import 'package:material_ui/material_ui.dart';

class AppColors {
  // Premium Black & White / Warm Monochrome Palette (BizLink Reference Style)
  static const Color background = Color(0xFFF7F7F5);
  static const Color backgroundTop = Color(0xFFF7F7F5);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color surfaceElevated = Color(0xFFFFFFFF);
  static const Color surfaceSecondary = Color(0xFFFAFAFA);
  static const Color surfaceMuted = Color(0xFFF0F0ED);
  static const Color surfaceDark = Color(0xFF141414); // Deep matte black
  static const Color surfaceDarkElevated = Color(0xFF1E1E1E);

  // Soft Tint Cards (matching reference: +1 yesterday blush, soft cream)
  static const Color cardBlush = Color(0xFFFDF1EE);
  static const Color cardPinkBg = Color(0xFFFDF1EE);
  static const Color cardBlushBorder = Color(0xFFF9D5CE);
  static const Color cardCream = Color(0xFFF8F7F2);
  static const Color cardCreamBorder = Color(0xFFEBE8DC);

  // Borders & Dividers
  static const Color border = Color(0xFFE8E8E4);
  static const Color borderSubtle = Color(0xFFF0F0EC);
  static const Color borderDark = Color(0xFF282828);

  // Brand / Primary Action: Pure Matte Black
  static const Color primary = Color(0xFF141414);
  static const Color primaryLight = Color(0xFFF0F0ED);
  static const Color primaryDark = Color(0xFF000000);
  static const Color accent = Color(0xFF141414);

  // Verdict / Risk Colors (Soft pastel badge backgrounds with high-contrast text)
  static const Color safe = Color(0xFF10B981);
  static const Color safeBg = Color(0xFFEDF7EE);
  static const Color safeText = Color(0xFF15803D);
  static const Color safeGlow = Color(0x2210B981);

  static const Color suspicious = Color(0xFFF59E0B);
  static const Color suspiciousBg = Color(0xFFFEF8E8);
  static const Color suspiciousText = Color(0xFFB45309);
  static const Color suspiciousGlow = Color(0x22F59E0B);

  static const Color dangerous = Color(0xFFE11D48);
  static const Color dangerousBg = Color(0xFFFDF0EE);
  static const Color dangerousText = Color(0xFFBE123C);
  static const Color dangerousGlow = Color(0x22E11D48);

  // Typography Tokens
  static const Color textPrimary = Color(0xFF111111); // Pure Deep Charcoal Black
  static const Color textSecondary = Color(0xFF6B7280); // Slate 500
  static const Color textMuted = Color(0xFF9CA3AF); // Slate 400
  static const Color textLight = Color(0xFFFFFFFF);

  // Highlights
  static const Color highlightBg = Color(0xFFFDF0EE);
  static const Color highlightBorder = Color(0xFFE11D48);

  // Gradients
  static const LinearGradient darkCardGradient = LinearGradient(
    colors: [Color(0xFF181818), Color(0xFF0F0F0F)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient activePillGradient = LinearGradient(
    colors: [Color(0xFF141414), Color(0xFF222222)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient cyberGradient = darkCardGradient;

  // Shadows
  static List<BoxShadow> get cardShadow => [
        const BoxShadow(
          color: Color(0x06000000),
          blurRadius: 14,
          offset: Offset(0, 3),
        ),
        const BoxShadow(
          color: Color(0x03000000),
          blurRadius: 3,
          offset: Offset(0, 1),
        ),
      ];

  static List<BoxShadow> get dockShadow => [
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.28),
          blurRadius: 24,
          offset: const Offset(0, 8),
          spreadRadius: -2,
        ),
      ];
}
