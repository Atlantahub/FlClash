part of '../state.dart';

typedef DynamicColorSeeds = ({
  Color? lightSeed,
  Color? darkSeed,
  Color accentColor,
});

extension DynamicColorSeedsExt on DynamicColorSeeds {
  Color seedOf(Brightness brightness) =>
      switch (brightness) {
        Brightness.light => lightSeed,
        Brightness.dark => darkSeed,
      } ??
      accentColor;
}

@Riverpod(keepAlive: true)
class DynamicColor extends _$DynamicColor {
  @override
  DynamicColorSeeds build() {
    return (
      lightSeed: null,
      darkSeed: null,
      accentColor: const Color(defaultPrimaryColor),
    );
  }

  void seed({Color? lightSeed, Color? darkSeed, required Color accentColor}) {
    state = (
      lightSeed: lightSeed,
      darkSeed: darkSeed,
      accentColor: accentColor,
    );
  }
}

@riverpod
ColorScheme genColorScheme(
  Ref ref,
  Brightness brightness, {
  Color? color,
  bool ignoreConfig = false,
  bool? pureBlack,
}) {
  final themeSetting = ref.watch(
    themeSettingProvider.select(
      (state) => (
        primaryColor: state.primaryColor,
        colorStyle: state.colorStyle,
        pureBlack: state.pureBlack,
      ),
    ),
  );
  final dynamicColor = ref.watch(dynamicColorProvider);
  final Color seedColor;
  if (color == null &&
      (ignoreConfig == true || themeSetting.primaryColor == null)) {
    seedColor = dynamicColor.seedOf(brightness);
  } else {
    seedColor = color ?? Color(themeSetting.primaryColor!);
  }
  return _cachedColorScheme(
    seedColor,
    brightness,
    themeSetting.colorStyle,
    pureBlack ?? themeSetting.pureBlack,
  );
}

const _maxCachedColorSchemes = 64;

final _colorSchemes = <(Color, Brightness, ColorStyle, bool), ColorScheme>{};

ColorScheme _cachedColorScheme(
  Color seedColor,
  Brightness brightness,
  ColorStyle style,
  bool pureBlack,
) {
  final key = (seedColor, brightness, style, pureBlack);
  final colorScheme =
      _colorSchemes.remove(key) ??
      _appScheme(seedColor, brightness, style).toPureBlack(pureBlack);
  _colorSchemes[key] = colorScheme;
  if (_colorSchemes.length > _maxCachedColorSchemes) {
    _colorSchemes.remove(_colorSchemes.keys.first);
  }
  return colorScheme;
}

ColorScheme _appScheme(Color seed, Brightness brightness, ColorStyle style) {
  final scheme = seededColorScheme(
    seedColor: seed,
    brightness: brightness,
    style: style,
  );
  if (seed != const Color(defaultPrimaryColor) || style != ColorStyle.vivid) {
    return scheme;
  }
  final dark = brightness == Brightness.dark;
  final accent = dark ? const Color(0xFF65CF74) : const Color(0xFF22863A);
  return scheme.copyWith(
    primary: accent,
    surfaceTint: accent,
    onPrimary: dark ? const Color(0xFF0C2310) : const Color(0xFFFFFFFF),
    onSurface: dark ? const Color(0xFFF2F3F0) : const Color(0xFF141514),
    onSurfaceVariant: dark ? const Color(0xFF9CA098) : const Color(0xFF666863),
    surface: dark ? const Color(0xFF111210) : const Color(0xFFF7F7F4),
    surfaceDim: dark ? const Color(0xFF111210) : const Color(0xFFE4E4DF),
    surfaceBright: dark ? const Color(0xFF3A3E38) : const Color(0xFFFFFFFF),
    surfaceContainerLowest: dark
        ? const Color(0xFF0B0C0A)
        : const Color(0xFFFFFFFF),
    surfaceContainerLow: dark
        ? const Color(0xFF161815)
        : const Color(0xFFF7F7F4),
    surfaceContainer: dark ? const Color(0xFF1B1D1A) : const Color(0xFFF2F2EE),
    surfaceContainerHigh: dark
        ? const Color(0xFF242723)
        : const Color(0xFFEAEAE5),
    surfaceContainerHighest: dark
        ? const Color(0xFF2E312C)
        : const Color(0xFFE3E3DD),
  );
}

typedef WindowBlurRequest = ({bool enabled, Brightness brightness, Color tint});

@riverpod
WindowBlurRequest windowBlurRequest(Ref ref) {
  final enabled = ref.watch(
    themeSettingProvider.select((state) => state.sidebarBlur),
  );
  final brightness = ref.watch(currentBrightnessProvider);
  final colorScheme = ref.watch(genColorSchemeProvider(brightness));
  return (
    enabled: enabled,
    brightness: brightness,
    tint: colorScheme.surfaceContainer,
  );
}

@riverpod
Brightness currentBrightness(Ref ref) {
  final themeMode = ref.watch(
    themeSettingProvider.select((state) => state.themeMode),
  );
  final systemBrightness = ref.watch(systemBrightnessProvider);
  return switch (themeMode) {
    ThemeMode.system => systemBrightness,
    ThemeMode.light => Brightness.light,
    ThemeMode.dark => Brightness.dark,
  };
}
