import 'package:material_ui/material_ui.dart';

/// Colours of MarketPlace. Pages use the theme or these, never their own.
abstract final class Brand {
  static const green = Color(0xFF0B5D3B);
  static const brightGreen = Color(0xFF16A34A);

  /// End of the button gradient; dark enough for white text.
  static const buttonGreen = Color(0xFF15803D);
  static const mint = Color(0xFFDFF3E4);
  static const cream = Color(0xFFFFF9EE);
  static const yellow = Color(0xFFFFF1C9);
  static const peach = Color(0xFFFFE4D1);
  static const sky = Color(0xFFDDEBFB);
  static const orange = Color(0xFFF97316);
  static const red = Color(0xFFDC2626);
  static const ink = Color(0xFF123524);
  static const muted = Color(0xFF5B6B60);

  static const greenGradient = LinearGradient(colors: [green, buttonGreen]);
}

ThemeData brandTheme(Brightness brightness) {
  final isLight = brightness == Brightness.light;
  T pick<T>(T light, T dark) => isLight ? light : dark;

  final background = pick(Brand.cream, const Color(0xFF0E1712));
  final surface = pick(Colors.white, const Color(0xFF18241D));
  final ink = pick(Brand.ink, const Color(0xFFEAF3EC));
  final muted = pick(Brand.muted, const Color(0xFFB3C2B8));
  final line = pick(const Color(0xFFE3E9E1), const Color(0xFF34453B));
  final colors =
      ColorScheme.fromSeed(
        seedColor: Brand.green,
        brightness: brightness,
      ).copyWith(
        primary: pick(Brand.green, const Color(0xFF6FDB98)),
        onPrimary: pick(Colors.white, const Color(0xFF05301D)),
        primaryContainer: pick(Brand.mint, const Color(0xFF1F4631)),
        onPrimaryContainer: ink,
        secondary: pick(const Color(0xFFB7791F), const Color(0xFFF5CF73)),
        secondaryContainer: pick(Brand.yellow, const Color(0xFF4A3C12)),
        onSecondaryContainer: pick(
          const Color(0xFF4A3500),
          const Color(0xFFFFEDBB),
        ),
        tertiary: Brand.orange,
        tertiaryContainer: pick(Brand.peach, const Color(0xFF55321C)),
        onTertiaryContainer: pick(
          const Color(0xFF6A2C00),
          const Color(0xFFFFDCC2),
        ),
        error: pick(Brand.red, const Color(0xFFFF9A92)),
        surface: surface,
        onSurface: ink,
        onSurfaceVariant: muted,
        outlineVariant: line,
      );

  final base = ThemeData(
    brightness: brightness,
    fontFamily: 'Poppins',
  ).textTheme;
  TextStyle? style(TextStyle? from, double size, FontWeight weight) =>
      from?.copyWith(fontSize: size, fontWeight: weight, color: ink);
  final text = base.copyWith(
    headlineMedium: style(base.headlineMedium, 30, FontWeight.w800),
    headlineSmall: style(base.headlineSmall, 25, FontWeight.w800),
    titleLarge: style(base.titleLarge, 21, FontWeight.w700),
    titleMedium: style(base.titleMedium, 17, FontWeight.w700),
    titleSmall: style(base.titleSmall, 15.5, FontWeight.w600),
    bodyLarge: style(base.bodyLarge, 16, FontWeight.w400),
    bodyMedium: style(base.bodyMedium, 15, FontWeight.w400),
    bodySmall: style(
      base.bodySmall,
      13.5,
      FontWeight.w400,
    )?.copyWith(color: muted),
    labelLarge: style(base.labelLarge, 15, FontWeight.w600),
    labelMedium: style(base.labelMedium, 13.5, FontWeight.w600),
    labelSmall: style(base.labelSmall, 13, FontWeight.w600),
  );

  final buttonShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(18),
  );
  OutlineInputBorder fieldBorder(Color color, [double width = 1]) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: BorderSide(color: color, width: width),
      );

  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    fontFamily: 'Poppins',
    colorScheme: colors,
    textTheme: text,
    scaffoldBackgroundColor: background,
    appBarTheme: AppBarTheme(
      centerTitle: false,
      scrolledUnderElevation: 0,
      backgroundColor: background,
      foregroundColor: ink,
      surfaceTintColor: Colors.transparent,
      titleTextStyle: text.titleLarge,
    ),
    navigationBarTheme: NavigationBarThemeData(
      height: 76,
      backgroundColor: surface,
      surfaceTintColor: Colors.transparent,
      elevation: 8,
      indicatorColor: colors.primaryContainer,
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          size: 26,
          color: states.contains(WidgetState.selected) ? colors.primary : muted,
        ),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => TextStyle(
          fontFamily: 'Poppins',
          // Labels must stay on one line on a small phone.
          fontSize: 11.5,
          letterSpacing: 0,
          fontWeight: FontWeight.w600,
          color: states.contains(WidgetState.selected) ? colors.primary : muted,
        ),
      ),
    ),
    cardTheme: CardThemeData(
      elevation: isLight ? 3 : 0,
      shadowColor: Brand.green.withValues(alpha: 0.22),
      margin: EdgeInsets.zero,
      color: surface,
      surfaceTintColor: Colors.transparent,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: surface,
      hintStyle: TextStyle(color: muted, fontSize: 15),
      border: fieldBorder(line),
      enabledBorder: fieldBorder(line),
      focusedBorder: fieldBorder(colors.primary, 2),
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 17),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style:
          FilledButton.styleFrom(
            minimumSize: const Size(56, 56),
            foregroundColor: Colors.white,
            shape: buttonShape,
            textStyle: text.labelLarge?.copyWith(
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ).copyWith(
            backgroundBuilder: (context, states, child) =>
                states.contains(WidgetState.disabled)
                ? child!
                : DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: Brand.greenGradient,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: child,
                  ),
          ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(56, 56),
        backgroundColor: surface,
        foregroundColor: colors.primary,
        side: BorderSide(color: colors.primary, width: 1.5),
        shape: buttonShape,
        textStyle: text.labelLarge?.copyWith(fontSize: 16),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: const Size(48, 48),
        foregroundColor: colors.primary,
        textStyle: text.labelLarge,
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: surface,
      side: BorderSide(color: line),
      shape: const StadiumBorder(),
      labelStyle: text.labelLarge,
    ),
    tabBarTheme: TabBarThemeData(
      labelStyle: text.labelLarge?.copyWith(fontWeight: FontWeight.w700),
      unselectedLabelStyle: text.labelLarge,
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: buttonShape,
    ),
  );
}

/// Extra facts that must be there but should not shout.
TextStyle? smallPrint(BuildContext context) =>
    Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: 12, height: 1.4);

/// Undoes the gradient, for tonal buttons with their own colour.
final plainButtonStyle = ButtonStyle(
  backgroundBuilder: (context, states, child) => child!,
);
