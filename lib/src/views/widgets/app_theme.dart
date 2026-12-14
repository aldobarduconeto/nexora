import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';

/// Escala de espaçamento (grade de 4 pt) usada em todo o app.
abstract final class AppSpace {
  static const double xxs = 2;
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double xxl = 32;
}

/// Raios de canto padronizados.
abstract final class AppRadius {
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 20;
  static const double pill = 999;
}

/// Paleta neutra inspirada nos mensageiros populares (WhatsApp/Telegram).
abstract final class _Neutral {
  // Escuro (azul-ardósia profundo)
  static const darkBackground = Color(0xFF0B141A);
  static const darkSurface = Color(0xFF111B21);
  static const darkContainerLow = Color(0xFF0F181E);
  static const darkContainer = Color(0xFF202C33);
  static const darkContainerHigh = Color(0xFF2A3942);
  static const darkOutline = Color(0xFF3B4A54);
  static const darkOutlineVariant = Color(0xFF222D34);
  static const darkOnSurface = Color(0xFFE9EDEF);
  static const darkOnSurfaceVariant = Color(0xFF8696A0);

  // AMOLED
  static const amoledSurface = Color(0xFF0A0A0B);
  static const amoledContainer = Color(0xFF141416);
  static const amoledContainerHigh = Color(0xFF1A1A1D);
  static const amoledOutlineVariant = Color(0xFF1F1F23);

  // Claro
  static const lightBackground = Color(0xFFFFFFFF);
  static const lightSurface = Color(0xFFFFFFFF);
  static const lightContainerLow = Color(0xFFF7F8FA);
  static const lightContainer = Color(0xFFF0F2F5);
  static const lightContainerHigh = Color(0xFFE9EDEF);
  static const lightOutline = Color(0xFFD1D7DB);
  static const lightOutlineVariant = Color(0xFFE9EDEF);
  static const lightOnSurface = Color(0xFF111B21);
  static const lightOnSurfaceVariant = Color(0xFF667781);
}

abstract final class AppTheme {
  /// Cores semânticas de status, independentes do destaque escolhido.
  static const success = Color(0xFF22C55E);
  static const warning = Color(0xFFF59E0B);
  static const danger = Color(0xFFEF4444);
  static const info = Color(0xFF3B82F6);
  static const communityAccent = Color(0xFF5865F2);

  static Color resolveAccentColor(String name) => switch (name) {
    'cyan' => const Color(0xFF06B6D4),
    'emerald' => const Color(0xFF10B981),
    'blue' => const Color(0xFF3B82F6),
    'purple' => const Color(0xFF8B5CF6),
    'amber' => const Color(0xFFF59E0B),
    'crimson' => const Color(0xFFF43F5E),
    'monochrome' => const Color(0xFFD4D4D8),
    _ => const Color(0xFF00A884), // Verde mensageiro (identidade Nexora)
  };

  /// Fundo da área de mensagens (tom "papel" no claro, ardósia no escuro).
  static Color chatBackground(ThemeData theme) {
    final dark = theme.brightness == Brightness.dark;
    final base = theme.scaffoldBackgroundColor;
    if (dark) return base == Colors.black ? Colors.black : _Neutral.darkBackground;
    return const Color(0xFFEFEAE2);
  }

  /// Cor do balão de mensagens enviadas, derivada do destaque.
  static Color sentBubble(ThemeData theme) {
    final dark = theme.brightness == Brightness.dark;
    final accent = theme.colorScheme.primary;
    return dark
        ? (Color.lerp(accent, const Color(0xFF0B141A), .58) ?? accent)
        : (Color.lerp(accent, Colors.white, .8) ?? accent);
  }

  /// Cor do balão de mensagens recebidas.
  static Color receivedBubble(ThemeData theme) =>
      theme.brightness == Brightness.dark
      ? theme.colorScheme.surfaceContainer
      : Colors.white;

  /// Cor de texto legível sobre [background].
  static Color onColor(Color background) => background.computeLuminance() > 0.42
      ? const Color(0xFF0B0B0C)
      : Colors.white;

  static ThemeData build(
    Brightness brightness,
    Color accent,
    bool animations, {
    bool isAmoled = false,
    double cardRadius = 14.0,
    bool reduceMotion = false,
  }) {
    final dark = brightness == Brightness.dark;
    final amoled = dark && isAmoled;

    final background = amoled
        ? Colors.black
        : (dark ? _Neutral.darkBackground : _Neutral.lightBackground);
    final surface = amoled
        ? _Neutral.amoledSurface
        : (dark ? _Neutral.darkSurface : _Neutral.lightSurface);
    final containerLow = amoled
        ? _Neutral.amoledSurface
        : (dark ? _Neutral.darkContainerLow : _Neutral.lightContainerLow);
    final container = amoled
        ? _Neutral.amoledContainer
        : (dark ? _Neutral.darkContainer : _Neutral.lightContainer);
    final containerHigh = amoled
        ? _Neutral.amoledContainerHigh
        : (dark ? _Neutral.darkContainerHigh : _Neutral.lightContainerHigh);
    final outlineVariant = amoled
        ? _Neutral.amoledOutlineVariant
        : (dark ? _Neutral.darkOutlineVariant : _Neutral.lightOutlineVariant);
    final outline = dark ? _Neutral.darkOutline : _Neutral.lightOutline;
    final onSurface = dark ? _Neutral.darkOnSurface : _Neutral.lightOnSurface;
    final onSurfaceVariant = dark
        ? _Neutral.darkOnSurfaceVariant
        : _Neutral.lightOnSurfaceVariant;

    // No modo claro, escurece o destaque para manter contraste AA em textos.
    final primary = dark
        ? accent
        : (Color.lerp(accent, const Color(0xFF0B132B), .28) ?? accent);
    final onPrimary = onColor(primary);
    final tonal = Color.alphaBlend(
      primary.withValues(alpha: dark ? 0.16 : 0.11),
      surface,
    );

    final base = ColorScheme.fromSeed(
      seedColor: accent,
      brightness: brightness,
    );
    final scheme = base.copyWith(
      primary: primary,
      onPrimary: onPrimary,
      primaryContainer: tonal,
      onPrimaryContainer: primary,
      secondaryContainer: tonal,
      onSecondaryContainer: dark
          ? primary
          : Color.lerp(primary, Colors.black, .1),
      surface: surface,
      onSurface: onSurface,
      onSurfaceVariant: onSurfaceVariant,
      surfaceContainerLowest: background,
      surfaceContainerLow: containerLow,
      surfaceContainer: container,
      surfaceContainerHigh: containerHigh,
      surfaceContainerHighest: containerHigh,
      surfaceTint: Colors.transparent,
      outline: outline,
      outlineVariant: outlineVariant,
      error: danger,
      onError: Colors.white,
      inverseSurface: dark ? const Color(0xFFF4F4F5) : const Color(0xFF18181B),
      onInverseSurface: dark
          ? const Color(0xFF18181B)
          : const Color(0xFFF4F4F5),
    );

    final textTheme = _textTheme(
      ThemeData(useMaterial3: true, colorScheme: scheme).textTheme,
      scheme,
    );

    final inputBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadius.xl + 4),
      borderSide: BorderSide.none,
    );
    final controlShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadius.md),
    );
    const pillShape = StadiumBorder();
    const buttonText = TextStyle(
      fontSize: 13.5,
      fontWeight: FontWeight.w600,
      letterSpacing: -0.1,
    );
    final hoverOverlay = onSurface.withValues(alpha: dark ? 0.06 : 0.04);

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      textTheme: textTheme,
      scaffoldBackgroundColor: background,
      canvasColor: background,
      visualDensity: VisualDensity.standard,
      splashFactory: InkRipple.splashFactory,
      hoverColor: hoverOverlay,
      highlightColor: Colors.transparent,
      dividerColor: outlineVariant,
      appBarTheme: AppBarTheme(
        backgroundColor: background,
        foregroundColor: onSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: textTheme.titleMedium?.copyWith(
          fontSize: 18,
          fontWeight: FontWeight.w600,
        ),
      ),
      cardTheme: CardThemeData(
        color: surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(cardRadius),
          side: BorderSide(color: outlineVariant.withValues(alpha: .7)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: dark ? container : surface,
        surfaceTintColor: Colors.transparent,
        elevation: 16,
        shadowColor: Colors.black.withValues(alpha: dark ? 0.5 : 0.2),
        titleTextStyle: textTheme.titleLarge,
        contentTextStyle: textTheme.bodyMedium?.copyWith(
          color: onSurfaceVariant,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.xl + 4),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: dark ? container : surface,
        modalBackgroundColor: dark ? container : surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        modalElevation: 0,
        showDragHandle: false,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(AppRadius.xl + 8),
          ),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: dark ? container : surface,
        surfaceTintColor: Colors.transparent,
        elevation: 8,
        shadowColor: Colors.black.withValues(alpha: dark ? 0.45 : 0.18),
        textStyle: textTheme.bodyMedium,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        elevation: 2,
        backgroundColor: scheme.inverseSurface,
        contentTextStyle: TextStyle(
          color: scheme.onInverseSurface,
          fontSize: 13.5,
          fontWeight: FontWeight.w500,
        ),
        actionTextColor: dark ? Color.lerp(primary, Colors.black, .35) : accent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: container,
        hoverColor: Colors.transparent,
        isDense: true,
        border: inputBorder,
        enabledBorder: inputBorder,
        disabledBorder: inputBorder.copyWith(
          borderSide: BorderSide(color: outlineVariant.withValues(alpha: .5)),
        ),
        focusedBorder: inputBorder.copyWith(
          borderSide: BorderSide(color: primary.withValues(alpha: .7), width: 1.2),
        ),
        errorBorder: inputBorder.copyWith(
          borderSide: const BorderSide(color: danger),
        ),
        focusedErrorBorder: inputBorder.copyWith(
          borderSide: const BorderSide(color: danger, width: 1.4),
        ),
        hintStyle: TextStyle(color: onSurfaceVariant.withValues(alpha: .8)),
        labelStyle: TextStyle(color: onSurfaceVariant),
        prefixIconColor: onSurfaceVariant,
        suffixIconColor: onSurfaceVariant,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 18,
          vertical: 13,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(44, 44),
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
          elevation: 0,
          textStyle: buttonText,
          shape: pillShape,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          minimumSize: const Size(44, 44),
          elevation: 0,
          backgroundColor: container,
          foregroundColor: onSurface,
          textStyle: buttonText,
          shape: pillShape,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(44, 44),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          foregroundColor: primary,
          side: BorderSide(color: outline),
          textStyle: buttonText,
          shape: pillShape,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(40, 40),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          foregroundColor: primary,
          textStyle: buttonText,
          shape: pillShape,
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          foregroundColor: onSurfaceVariant,
          shape: const CircleBorder(),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: primary,
        foregroundColor: onPrimary,
        elevation: 3,
        focusElevation: 4,
        hoverElevation: 5,
        highlightElevation: 6,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: container,
        selectedColor: tonal,
        secondarySelectedColor: tonal,
        checkmarkColor: primary,
        showCheckmark: false,
        labelStyle: textTheme.labelLarge?.copyWith(fontSize: 13),
        secondaryLabelStyle: textTheme.labelLarge?.copyWith(
          fontSize: 13,
          color: primary,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        shape: pillShape,
        side: BorderSide.none,
      ),
      listTileTheme: ListTileThemeData(
        iconColor: onSurfaceVariant,
        textColor: onSurface,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16),
        minVerticalPadding: 10,
        horizontalTitleGap: 14,
        titleTextStyle: textTheme.bodyLarge?.copyWith(
          fontSize: 14.5,
          fontWeight: FontWeight.w500,
        ),
        subtitleTextStyle: textTheme.bodySmall?.copyWith(height: 1.35),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? onPrimary
              : (dark ? const Color(0xFFD4D4D8) : Colors.white),
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? primary
              : (dark ? containerHigh : const Color(0xFFD4D4D8)),
        ),
        trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
        thumbIcon: WidgetStateProperty.all(const Icon(null)),
      ),
      checkboxTheme: CheckboxThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
        side: BorderSide(color: outline, width: 1.4),
      ),
      radioTheme: RadioThemeData(
        fillColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? primary : outline,
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          backgroundColor: surface,
          selectedBackgroundColor: tonal,
          selectedForegroundColor: primary,
          side: BorderSide(color: outlineVariant),
          textStyle: buttonText.copyWith(fontSize: 12.5),
          shape: controlShape,
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: primary,
        linearTrackColor: containerHigh,
        circularTrackColor: Colors.transparent,
      ),
      badgeTheme: BadgeThemeData(
        backgroundColor: primary,
        textColor: onPrimary,
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: primary,
        selectionColor: primary.withValues(alpha: 0.28),
        selectionHandleColor: primary,
      ),
      dividerTheme: DividerThemeData(
        color: outlineVariant,
        space: 1,
        thickness: 1,
      ),
      scrollbarTheme: ScrollbarThemeData(
        radius: const Radius.circular(8),
        thickness: WidgetStateProperty.all(6),
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.hovered) ||
              states.contains(WidgetState.dragged)) {
            return onSurfaceVariant.withValues(alpha: 0.45);
          }
          return onSurfaceVariant.withValues(alpha: 0.2);
        }),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        indicatorColor: tonal,
        height: 72,
        indicatorShape: pillShape,
        elevation: 0,
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            size: 22,
            color: states.contains(WidgetState.selected)
                ? primary
                : onSurfaceVariant,
          ),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 11.5,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            color: selected ? onSurface : onSurfaceVariant,
          );
        }),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: surface,
        indicatorColor: tonal,
        useIndicator: true,
        indicatorShape: pillShape,
        selectedIconTheme: IconThemeData(color: primary, size: 21),
        unselectedIconTheme: IconThemeData(color: onSurfaceVariant, size: 21),
        selectedLabelTextStyle: TextStyle(
          color: onSurface,
          fontWeight: FontWeight.w600,
          fontSize: 12,
        ),
        unselectedLabelTextStyle: TextStyle(
          color: onSurfaceVariant,
          fontWeight: FontWeight.w500,
          fontSize: 12,
        ),
      ),
      tooltipTheme: TooltipThemeData(
        waitDuration: const Duration(milliseconds: 400),
        showDuration: const Duration(milliseconds: 2500),
        triggerMode: TooltipTriggerMode.longPress,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        decoration: BoxDecoration(
          color: scheme.inverseSurface,
          borderRadius: BorderRadius.circular(6),
        ),
        textStyle: TextStyle(
          color: scheme.onInverseSurface,
          fontSize: 11.5,
          fontWeight: FontWeight.w500,
        ),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: primary,
        inactiveTrackColor: containerHigh,
        thumbColor: primary,
        overlayColor: primary.withValues(alpha: 0.12),
        trackHeight: 4.0,
      ),
      pageTransitionsTheme: (animations && !reduceMotion)
          ? const PageTransitionsTheme(
              builders: {
                TargetPlatform.android: PredictiveBackPageTransitionsBuilder(),
                TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
                TargetPlatform.windows: FadeForwardsPageTransitionsBuilder(),
                TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
                TargetPlatform.linux: FadeForwardsPageTransitionsBuilder(),
              },
            )
          : PageTransitionsTheme(
              builders: {
                for (final platform in TargetPlatform.values)
                  platform: const _NoTransition(),
              },
            ),
    );
  }

  static TextTheme _textTheme(TextTheme base, ColorScheme scheme) {
    TextStyle? tune(
      TextStyle? style, {
      double? size,
      FontWeight? weight,
      double? spacing,
      double? height,
      Color? color,
    }) => style?.copyWith(
      fontSize: size,
      fontWeight: weight,
      letterSpacing: spacing,
      height: height,
      color: color,
    );

    return base.copyWith(
      displaySmall: tune(
        base.displaySmall,
        weight: FontWeight.w700,
        spacing: -1.2,
      ),
      headlineLarge: tune(
        base.headlineLarge,
        size: 30,
        weight: FontWeight.w700,
        spacing: -1.0,
        height: 1.15,
      ),
      headlineMedium: tune(
        base.headlineMedium,
        size: 26,
        weight: FontWeight.w700,
        spacing: -0.8,
        height: 1.15,
      ),
      headlineSmall: tune(
        base.headlineSmall,
        size: 22,
        weight: FontWeight.w700,
        spacing: -0.6,
        height: 1.2,
      ),
      titleLarge: tune(
        base.titleLarge,
        size: 18,
        weight: FontWeight.w600,
        spacing: -0.4,
        height: 1.25,
      ),
      titleMedium: tune(
        base.titleMedium,
        size: 15,
        weight: FontWeight.w600,
        spacing: -0.2,
        height: 1.3,
      ),
      titleSmall: tune(
        base.titleSmall,
        size: 13.5,
        weight: FontWeight.w600,
        spacing: -0.1,
      ),
      bodyLarge: tune(base.bodyLarge, size: 15, spacing: -0.1, height: 1.45),
      bodyMedium: tune(base.bodyMedium, size: 14, spacing: -0.05, height: 1.45),
      bodySmall: tune(
        base.bodySmall,
        size: 12.5,
        height: 1.4,
        color: scheme.onSurfaceVariant,
      ),
      labelLarge: tune(
        base.labelLarge,
        size: 13.5,
        weight: FontWeight.w600,
        spacing: -0.1,
      ),
      labelMedium: tune(
        base.labelMedium,
        size: 12,
        weight: FontWeight.w600,
        spacing: 0,
      ),
      labelSmall: tune(
        base.labelSmall,
        size: 11,
        weight: FontWeight.w600,
        spacing: 0.2,
      ),
    );
  }

  /// Formata uma chave Base64 Ed25519 em impressão digital compacta e legível.
  static String formatKeyPreview(String key) {
    final trimmed = key.trim();
    if (trimmed.length <= 16) return trimmed;
    final clean = trimmed.replaceAll('=', '');
    if (clean.length < 12) return trimmed;
    return '${clean.substring(0, 6)}••••${clean.substring(clean.length - 6)}';
  }
}

class _NoTransition extends PageTransitionsBuilder {
  const _NoTransition();
  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => child;
}

class PageHeading extends StatelessWidget {
  const PageHeading({
    super.key,
    required this.title,
    this.description,
    this.badge,
    this.actions = const [],
  });

  final String title;
  final String? description;
  final Widget? badge;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final heading = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (badge != null) ...[badge!, const SizedBox(height: AppSpace.sm)],
        Text(
          title,
          style: theme.textTheme.headlineSmall?.copyWith(
            fontSize: 24,
            letterSpacing: -0.4,
          ),
        ),
        if (description case final subtitle?) ...[
          const SizedBox(height: AppSpace.xs),
          Text(
            subtitle,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
    if (actions.isEmpty) return heading;

    final controls = Wrap(
      spacing: AppSpace.sm,
      runSpacing: AppSpace.sm,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: actions,
    );
    return LayoutBuilder(
      builder: (context, constraints) =>
          constraints.maxWidth >= 620 &&
              MediaQuery.textScalerOf(context).scale(14) < 20
          ? Row(
              children: [
                Expanded(child: heading),
                const SizedBox(width: AppSpace.lg),
                Flexible(
                  child: Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: controls,
                  ),
                ),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                heading,
                const SizedBox(height: AppSpace.md),
                controls,
              ],
            ),
    );
  }
}

/// Cartão plano com borda fina. O nome é mantido por compatibilidade.
class FrostedCard extends StatefulWidget {
  const FrostedCard({
    super.key,
    required this.child,
    this.borderRadius,
    this.padding = const EdgeInsets.all(20),
    this.borderWidth = 1.0,
    this.borderColor,
    this.border,
    this.backgroundColor,
    this.elevated = false,
    this.onTap,
  });

  final Widget child;
  final dynamic borderRadius;
  final EdgeInsetsGeometry padding;
  final double borderWidth;
  final Color? borderColor;
  final BoxBorder? border;
  final Color? backgroundColor;
  final bool elevated;
  final VoidCallback? onTap;

  @override
  State<FrostedCard> createState() => _FrostedCardState();
}

class _FrostedCardState extends State<FrostedCard> {
  bool _hovered = false;

  BorderRadius _resolveRadius() {
    if (widget.borderRadius is BorderRadius) {
      return widget.borderRadius as BorderRadius;
    }
    if (widget.borderRadius is num) {
      return BorderRadius.circular((widget.borderRadius as num).toDouble());
    }
    return BorderRadius.circular(AppRadius.lg);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final radius = _resolveRadius();
    final interactive = widget.onTap != null;

    final border =
        widget.border ??
        Border.all(
          color:
              widget.borderColor ??
              (_hovered && interactive
                  ? colors.outline
                  : colors.outlineVariant),
          width: widget.borderWidth,
        );

    final baseBg = widget.backgroundColor ?? colors.surface;
    final background = _hovered && interactive
        ? Color.alphaBlend(
            colors.onSurface.withValues(alpha: isDark ? 0.03 : 0.015),
            baseBg,
          )
        : baseBg;

    Widget content = Padding(padding: widget.padding, child: widget.child);
    if (interactive) {
      content = MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: radius,
            onTap: widget.onTap,
            child: content,
          ),
        ),
      );
    }

    return AnimatedContainer(
      duration: const Duration(milliseconds: 140),
      curve: Curves.easeOut,
      decoration: BoxDecoration(
        color: background,
        borderRadius: radius,
        border: border,
        boxShadow: widget.elevated
            ? [
                BoxShadow(
                  color: (isDark ? Colors.black : colors.shadow).withValues(
                    alpha: isDark ? 0.22 : 0.07,
                  ),
                  blurRadius: isDark ? 18 : 24,
                  spreadRadius: -6,
                  offset: const Offset(0, 8),
                ),
              ]
            : null,
      ),
      child: ClipRRect(borderRadius: radius, child: content),
    );
  }
}

/// Fundo de destaque discreto: uma leve lavagem de cor no topo.
class AmbientBackdrop extends StatelessWidget {
  const AmbientBackdrop({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Stack(
      fit: StackFit.expand,
      children: [
        IgnorePointer(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.center,
                colors: [
                  colors.primary.withValues(alpha: isDark ? 0.05 : 0.04),
                  Colors.transparent,
                ],
              ),
            ),
          ),
        ),
        child,
      ],
    );
  }
}

class PageFrame extends StatelessWidget {
  const PageFrame({super.key, required this.child, this.maxWidth = 940});
  final Widget child;
  final double maxWidth;

  static double gutter(double width) =>
      width < 420 ? 16 : (width < 720 ? 20 : 28);

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: child,
    ),
  );
}

class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 40});
  final double size;
  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(size * .26),
      child: Image.asset(
        'assets/icon.png',
        width: size,
        height: size,
        filterQuality: FilterQuality.high,
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Componentes compartilhados do sistema de design
// ---------------------------------------------------------------------------

/// Rótulo de seção discreto (estilo Linear / iOS agrupado).
class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key, this.trailing, this.padding});

  final String text;
  final Widget? trailing;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding:
          padding ??
          const EdgeInsets.fromLTRB(AppSpace.xs, 0, AppSpace.xs, AppSpace.sm),
      child: Row(
        children: [
          Expanded(
            child: Text(
              text,
              style: theme.textTheme.labelLarge?.copyWith(
                color: theme.colorScheme.primary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// Ícone dentro de um quadrado arredondado suave.
class IconTile extends StatelessWidget {
  const IconTile(
    this.icon, {
    super.key,
    this.color,
    this.size = 32,
    this.filled = false,
  });

  final IconData icon;
  final Color? color;
  final double size;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final tint = color ?? colors.primary;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: filled ? tint : tint.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(size * 0.3),
      ),
      child: Icon(
        icon,
        size: size * 0.52,
        color: filled ? AppTheme.onColor(tint) : tint,
      ),
    );
  }
}

/// Pílula compacta para estados (online, criptografado, avisos...).
class StatusPill extends StatelessWidget {
  const StatusPill({
    super.key,
    required this.label,
    this.color,
    this.icon,
    this.showDot = false,
  });

  final String label;
  final Color? color;
  final IconData? icon;
  final bool showDot;

  @override
  Widget build(BuildContext context) {
    final tint = color ?? Theme.of(context).colorScheme.primary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: tint.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showDot) ...[
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(color: tint, shape: BoxShape.circle),
            ),
            const SizedBox(width: 5),
          ] else if (icon != null) ...[
            Icon(icon, size: 12, color: tint),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: tint,
              height: 1.2,
            ),
          ),
        ],
      ),
    );
  }
}

/// Filtro segmentado em forma de pílula, com contador opcional.
class FilterPill extends StatelessWidget {
  const FilterPill({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
    this.count,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;
  final int? count;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final foreground = selected ? colors.primary : colors.onSurfaceVariant;
    return Material(
      color: selected ? colors.primaryContainer : colors.surfaceContainer,
      borderRadius: BorderRadius.circular(AppRadius.pill),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.pill),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 15, color: foreground),
                const SizedBox(width: 6),
              ],
              Text(
                label,
                style: theme.textTheme.labelLarge?.copyWith(
                  fontSize: 13,
                  color: foreground,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                ),
              ),
              if (count case final value? when value > 0) ...[
                const SizedBox(width: 6),
                Text(
                  '$value',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: foreground.withValues(alpha: 0.8),
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Estado vazio centralizado com ícone, título, texto e ações.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.actions = const [],
  });

  final IconData icon;
  final String title;
  final String? message;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 380),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: colors.primaryContainer,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 32, color: colors.primary),
          ),
          const SizedBox(height: AppSpace.lg),
          Text(
            title,
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium,
          ),
          if (message != null) ...[
            const SizedBox(height: AppSpace.xs + 2),
            Text(
              message!,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ],
          if (actions.isNotEmpty) ...[
            const SizedBox(height: AppSpace.xl - 4),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: AppSpace.sm,
              runSpacing: AppSpace.sm,
              children: actions,
            ),
          ],
        ],
      ),
    );
  }
}

/// Grupo de linhas em cartão (estilo lista agrupada do iOS).
class GroupedSection extends StatelessWidget {
  const GroupedSection({
    super.key,
    required this.children,
    this.title,
    this.footer,
    this.margin = const EdgeInsets.only(bottom: AppSpace.xl),
  });

  final String? title;
  final String? footer;
  final List<Widget> children;
  final EdgeInsetsGeometry margin;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      final child = children[i];
      if (child is Divider) {
        rows.add(child);
        continue;
      }
      if (rows.isNotEmpty && rows.last is! Divider) {
        rows.add(const Divider(height: 1, indent: 16));
      }
      rows.add(child);
    }
    return Padding(
      padding: margin,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title != null) SectionLabel(title!),
          DecoratedBox(
            decoration: BoxDecoration(
              color: theme.brightness == Brightness.dark
                  ? colors.surface
                  : colors.surfaceContainerLow,
              borderRadius: BorderRadius.circular(AppRadius.xl),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.xl),
              child: Material(
                type: MaterialType.transparency,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: rows,
                ),
              ),
            ),
          ),
          if (footer != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpace.xs,
                AppSpace.sm,
                AppSpace.xs,
                0,
              ),
              child: Text(footer!, style: theme.textTheme.bodySmall),
            ),
        ],
      ),
    );
  }
}

/// Alça de arraste para bottom sheets.
class SheetHandle extends StatelessWidget {
  const SheetHandle({super.key});

  @override
  Widget build(BuildContext context) => Center(
    child: Container(
      margin: const EdgeInsets.only(top: 10, bottom: 6),
      width: 36,
      height: 4,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.outline,
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
    ),
  );
}
