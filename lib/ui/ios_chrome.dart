import 'package:cupertino_ui/cupertino_ui.dart'
    show CupertinoPageTransitionsBuilder, CupertinoThemeData;
import 'package:material_ui/material_ui.dart';

const iosGroupedBackground = Color(0xFFF2F2F7);
const iosBarBackground = Color(0xFFF9F9F9);

bool cupertinoPlatform(BuildContext context) {
  return Theme.of(context).platform == TargetPlatform.iOS;
}

/// Material screens, drawn with iOS chrome: San Francisco, no ripple, flat bars.
ThemeData withIosChrome(ThemeData theme) {
  if (theme.platform != TargetPlatform.iOS) return theme;
  return theme.copyWith(
    splashFactory: NoSplash.splashFactory,
    highlightColor: const Color(0x00000000),
    scaffoldBackgroundColor: iosGroupedBackground,
    canvasColor: const Color(0xFFFFFFFF),
    dividerColor: const Color(0xFFC6C6C8),
    appBarTheme: const AppBarTheme(
      backgroundColor: iosBarBackground,
      foregroundColor: Color(0xFF000000),
      elevation: 0,
      scrolledUnderElevation: 0,
      surfaceTintColor: Color(0x00000000),
      centerTitle: true,
    ),
    snackBarTheme: const SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: Color(0xFF1C1C1E),
    ),
    textTheme: theme.textTheme.apply(fontFamily: '.AppleSystemUIFont'),
    primaryTextTheme: theme.primaryTextTheme.apply(
      fontFamily: '.AppleSystemUIFont',
    ),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {TargetPlatform.iOS: CupertinoPageTransitionsBuilder()},
    ),
    cupertinoOverrideTheme: const CupertinoThemeData(
      primaryColor: Color(0xFF1F6B4A),
      scaffoldBackgroundColor: iosGroupedBackground,
      barBackgroundColor: iosBarBackground,
      applyThemeToAll: true,
    ),
  );
}
