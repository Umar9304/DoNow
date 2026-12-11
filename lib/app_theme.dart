import 'package:flutter/material.dart';

// Central place for all colors and styles used across the app.
// Change things here and they update everywhere.
class AppTheme {
  // backgrounds
  static const bg = Color(0xFF0D0D0F);
  static const surface = Color(0xFF141416);
  static const card = Color(0xFF1C1C1F);
  static const cardHigh = Color(0xFF232327);

  // blue accent
  static const accent = Color(0xFF3B82F6);
  static const accentLight = Color(0xFF60A5FA);
  static const accentDim = Color(0x333B82F6);

  // text
  static const textPrimary = Color(0xFFF0F0F5);
  static const textSecondary = Color(0xFF8A8A9A);
  static const textMuted = Color(0xFF4A4A5A);

  // gradient used on cards and the drawer header
  static const gradientPrimary = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF1E3A5F), Color(0xFF0D0D0F)],
  );

  static const gradientAccent = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF3B82F6), Color(0xFF1D4ED8)],
  );

  // glass effect used on overlapping cards
  static BoxDecoration glassCard({double radius = 16, bool border = true}) {
    return BoxDecoration(
      color: card,
      borderRadius: BorderRadius.circular(radius),
      border: border
          ? Border.all(color: Colors.white.withOpacity(0.06), width: 1)
          : null,
      boxShadow: [
        BoxShadow(
          color: Colors.black.withOpacity(0.3),
          blurRadius: 20,
          offset: const Offset(0, 4),
        ),
      ],
    );
  }

  static BoxDecoration accentCard({double radius = 16}) {
    return BoxDecoration(
      gradient: gradientAccent,
      borderRadius: BorderRadius.circular(radius),
      boxShadow: [
        BoxShadow(
          color: accent.withOpacity(0.3),
          blurRadius: 20,
          offset: const Offset(0, 4),
        ),
      ],
    );
  }

  // shared input decoration
  static InputDecoration inputDecoration(String hint, {IconData? icon}) {
    return InputDecoration(
      filled: true,
      fillColor: cardHigh,
      hintText: hint,
      hintStyle: const TextStyle(color: textMuted, fontSize: 14),
      prefixIcon: icon != null ? Icon(icon, color: textMuted, size: 18) : null,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: accent, width: 1.5),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    );
  }

  // primary button style
  static ButtonStyle primaryButton({double radius = 14}) {
    return ElevatedButton.styleFrom(
      backgroundColor: accent,
      foregroundColor: Colors.white,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius)),
      padding: const EdgeInsets.symmetric(vertical: 14),
    );
  }

  // secondary (ghost) button style
  static ButtonStyle secondaryButton({double radius = 14}) {
    return ElevatedButton.styleFrom(
      backgroundColor: cardHigh,
      foregroundColor: textPrimary,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(radius),
        side: BorderSide(color: Colors.white.withOpacity(0.08)),
      ),
      padding: const EdgeInsets.symmetric(vertical: 14),
    );
  }
}
