import 'package:material_ui/material_ui.dart';
import 'package:neolabs_flutter/neolabs_flutter.dart'
    show
        NeoLabsPalette,
        NeoLabsTheme,
        kNeoFontMono,
        kNeoFontPackage,
        neoSectionEyebrowStyle,
        paletteFor;

import 'main_spacing.dart';

export 'package:neolabs_flutter/neolabs_flutter.dart'
    show NeoLabsPalette, darkPalette, lightPalette, paletteFor, paletteOf;

/// Canonical color tokens for the shared "Control Surface" design system,
/// sourced directly from `neolabs_flutter` so all NeoLabs apps stay in sync.
typedef NeoRecallPalette = NeoLabsPalette;

extension NeoRecallPaletteTokens on NeoLabsPalette {
  bool get isDark => bgPrimary.computeLuminance() < 0.5;
  Color get secondary =>
      isDark ? const Color(0xFFDE8A78) : const Color(0xFFAE473C);
  Color get onAccent =>
      isDark ? const Color(0xFF0E1511) : const Color(0xFFFFFFFF);
  Color get shadow =>
      isDark ? const Color(0x2E000000) : const Color(0x1F000000);

  // Back-compat aliases used across the app.
  Color get scaffold => bgPrimary;
  Color get surface => bgCard;
  Color get surfaceRaised => bgSecondary;
  Color get surfaceMuted => bgTertiary;
  Color get text => textPrimary;
  Color get textSoft => textSecondary;
  Color get accentStrong => accentHover;
  Color get accentSoft => accentMuted;
  Color get error => danger;
}

NeoRecallPalette neoRecallPaletteFor(Brightness brightness) =>
    paletteFor(brightness);

NeoRecallPalette neoRecallPaletteOf(BuildContext context) =>
    neoRecallPaletteFor(Theme.of(context).brightness);

/// Section labels — shared neutral eyebrow style across NeoLabs apps.
TextStyle sectionEyebrowStyle(NeoRecallPalette palette) =>
    neoSectionEyebrowStyle(palette);

/// Numeric runs that must not shift width as they tick — clocks, durations,
/// byte counts, battery percentages.
TextStyle monoMetricStyle(
  NeoRecallPalette palette, {
  double size = 11.5,
  Color? color,
  FontWeight weight = FontWeight.w500,
}) => TextStyle(
  fontFamily: kNeoFontMono,
  package: kNeoFontPackage,
  fontSize: size,
  fontWeight: weight,
  color: color ?? palette.textMuted,
  fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
);

TextStyle displayTitleStyle(NeoRecallPalette palette, {double size = 26}) =>
    TextStyle(
      color: palette.textPrimary,
      fontWeight: FontWeight.w700,
      fontSize: size,
      letterSpacing: -0.85,
      height: 1.1,
    );

TextStyle heroTitleStyle(NeoRecallPalette palette, {double size = 22}) =>
    TextStyle(
      color: palette.textPrimary,
      fontWeight: FontWeight.w700,
      fontSize: size,
      letterSpacing: -0.7,
      height: 1.15,
    );

ThemeData buildNeoRecallTheme(Brightness brightness) {
  final palette = neoRecallPaletteFor(brightness);
  final base = NeoLabsTheme.build(brightness, palette: palette);

  return base.copyWith(
    focusColor: palette.accent.withValues(alpha: 0.2),
    colorScheme: base.colorScheme.copyWith(tertiary: palette.secondary),
    listTileTheme: ListTileThemeData(
      iconColor: palette.textSecondary,
      textColor: palette.textPrimary,
      selectedColor: palette.accent,
      selectedTileColor: palette.bgTertiary,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.input),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: palette.bgPrimary,
      surfaceTintColor: Colors.transparent,
      indicatorColor: Colors.transparent,
      elevation: 0,
      height: 64,
      labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      iconTheme: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return IconThemeData(
          size: 21,
          color: selected ? palette.accent : palette.textMuted,
        );
      }),
      labelTextStyle: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w600,
          color: selected ? palette.accent : palette.textMuted,
        );
      }),
    ),
    drawerTheme: DrawerThemeData(
      backgroundColor: palette.bgSecondary,
      surfaceTintColor: Colors.transparent,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: palette.bgCard,
      surfaceTintColor: Colors.transparent,
      modalBackgroundColor: palette.bgCard,
      elevation: 0,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppRadius.panel),
        ),
      ),
    ),
  );
}
