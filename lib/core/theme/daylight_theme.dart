import 'package:flutter/material.dart';

/// Daylight Engineering Cartography color tokens & typography scale.
/// Designed for extended control-room viewing without dark-mode eye strain.
abstract final class DaylightThemeTokens {
  // Canvas & Coordinate Grid
  static const Color canvasBackground = Color(0xFFF4F6F8);
  static const Color canvasPaperTint = Color(0xFFEEF2F5);
  static const Color gridMinor = Color(0xFFDCE3EA);
  static const Color gridMajor = Color(0xFFC5D0DC);

  // HUD & Frosted Off-White Surfaces
  static const Color surfaceHud = Color(0xF5FFFFFF);
  static const Color surfaceSubtle = Color(0xFFF8FAFC);
  static const Color surfaceChip = Color(0xFFF1F5F9);
  static const Color borderSubtle = Color(0xFFCBD5E1);
  static const Color borderStrong = Color(0xFF94A3B8);

  // Typography
  static const Color textPrimary = Color(0xFF0F172A);
  static const Color textSecondary = Color(0xFF475569);
  static const Color textMuted = Color(0xFF64748B);

  // Geography & Civil Features
  static const Color seaFill = Color(0xFFDCEEF7);
  static const Color seaStroke = Color(0xFF0284C7);
  static const Color roadFill = Color(0xFFE2E8F0);
  static const Color roadEdge = Color(0xFFCBD5E1);
  static const Color roadCenter = Color(0xFF94A3B8);
  static const Color dikeFill = Color(0xFFE5EAEF);
  static const Color dikeBorder = Color(0xFF94A3B8);

  // Pipeline & Operational Status (High-contrast on light paper)
  static const Color pipePrimary = Color(0xFF0284C7); // Cobalt blue
  static const Color pipeActiveAlt = Color(0xFF059669); // Industrial emerald
  static const Color pipeSecondary = Color(0xFF475569); // Slate / standby
  static const Color pipeCement = Color(0xFF0F766E); // Deep teal cement-lined
  static const Color statusOpen = Color(0xFF059669); // Emerald
  static const Color statusClosed = Color(0xFFD97706); // Amber isolation
  static const Color statusAlarm = Color(0xFFDC2626); // Crimson alarm
  static const Color selectionAccent = Color(0xFF0284C7);
  static const Color connectorPurple = Color(0xFF6D28D9);

  // Metallic / Shadow helpers
  static const Color shadowSoft = Color(0x260F172A);
  static const Color shadowPipe = Color(0x1F0F172A);
  static const Color tankSteelLight = Color(0xFFF8FAFC);
  static const Color tankSteelMid = Color(0xFFD8E1EA);
  static const Color tankSteelDark = Color(0xFF8FA0B2);

  static const List<BoxShadow> hudShadow = [
    BoxShadow(
      color: Color(0x140F172A),
      blurRadius: 14,
      offset: Offset(0, 4),
    ),
  ];

  static ThemeData buildMaterialTheme() {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      scaffoldBackgroundColor: canvasBackground,
      colorScheme: ColorScheme.fromSeed(
        seedColor: pipePrimary,
        brightness: Brightness.light,
        surface: surfaceHud,
        primary: pipePrimary,
        secondary: pipeActiveAlt,
        error: statusAlarm,
      ),
      dividerColor: borderSubtle,
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: textPrimary,
          borderRadius: BorderRadius.circular(6),
        ),
        textStyle: const TextStyle(color: Colors.white, fontSize: 11),
      ),
    );
  }
}
