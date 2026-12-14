import 'package:flutter/material.dart';
import 'package:nexora/src/views/widgets/app_theme.dart';

/// Cor do indicador de presença online.
abstract final class AppOnline {
  static const color = Color(0xFF25D366);
}

/// Avatar procedural derivado deterministicamente da chave pública ou identificador.
class CryptoAvatar extends StatelessWidget {
  const CryptoAvatar({
    super.key,
    required this.seedKey,
    required this.title,
    this.isGroup = false,
    this.isCommunity = false,
    this.isSavedMessages = false,
    this.size = 46,
    this.isBlocked = false,
    this.isOnline = false,
  });

  final String seedKey;
  final String title;
  final bool isGroup;
  final bool isCommunity;
  final bool isSavedMessages;
  final double size;
  final bool isBlocked;
  final bool isOnline;

  Widget _wrapOnline(BuildContext context, Widget avatar) {
    if (!isOnline || isBlocked) return avatar;
    final surface = Theme.of(context).colorScheme.surface;
    final dotSize = (size * 0.25).clamp(9.0, 14.0);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        avatar,
        Positioned(
          right: -1,
          bottom: -1,
          child: Container(
            width: dotSize,
            height: dotSize,
            decoration: BoxDecoration(
              color: AppOnline.color,
              shape: BoxShape.circle,
              border: Border.all(color: surface, width: 2),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    if (isBlocked) {
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: colors.errorContainer.withValues(alpha: .5),
          shape: BoxShape.circle,
          border: Border.all(color: colors.error.withValues(alpha: .4)),
        ),
        alignment: Alignment.center,
        child: Icon(Icons.block_rounded, size: size * .46, color: colors.error),
      );
    }

    if (isSavedMessages) {
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              colors.primary.withValues(alpha: .22),
              colors.primaryContainer.withValues(alpha: .65),
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          shape: BoxShape.circle,
        ),
        alignment: Alignment.center,
        child: Icon(
          Icons.bookmark_rounded,
          size: size * .48,
          color: colors.primary,
        ),
      );
    }

    if (isCommunity) {
      return _wrapOnline(
        context,
        Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                AppTheme.communityAccent,
                Color.lerp(
                      AppTheme.communityAccent,
                      const Color(0xFF9B59F6),
                      0.38,
                    ) ??
                    AppTheme.communityAccent,
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            shape: BoxShape.circle,
          ),
          alignment: Alignment.center,
          child: Icon(
            Icons.hub_rounded,
            size: size * .48,
            color: Colors.white,
          ),
        ),
      );
    }

    if (isGroup) {
      return _wrapOnline(
        context,
        Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                colors.primaryContainer,
                colors.primaryContainer.withValues(alpha: .65),
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            shape: BoxShape.circle,
          ),
          alignment: Alignment.center,
          child: Icon(
            Icons.groups_rounded,
            size: size * .5,
            color: colors.onPrimaryContainer,
          ),
        ),
      );
    }

    // Derivação de cor primária e secundária a partir dos bytes da chave
    final hash = seedKey.codeUnits.fold<int>(0, (prev, elem) => (prev * 31 + elem) & 0x7FFFFFFF);
    final hueA = hash % 360;
    final hueB = (hueA + 44) % 360;

    final colorA = HSLColor.fromAHSL(1, hueA.toDouble(), 0.55, 0.52).toColor();
    final colorB = HSLColor.fromAHSL(1, hueB.toDouble(), 0.6, 0.42).toColor();

    final cleanTitle = title.trim();
    String initials = '?';
    if (cleanTitle.isNotEmpty) {
      final parts = cleanTitle.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
      if (parts.length >= 2 && size >= 40) {
        initials = '${parts.first[0]}${parts.last[0]}'.toUpperCase();
      } else {
        initials = cleanTitle.substring(0, 1).toUpperCase();
      }
    } else if (seedKey.isNotEmpty) {
      initials = seedKey.substring(0, 1).toUpperCase();
    }

    return _wrapOnline(
      context,
      Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [colorA, colorB],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          shape: BoxShape.circle,
        ),
        alignment: Alignment.center,
        child: Text(
          initials,
          style: TextStyle(
            color: Colors.white,
            fontSize: initials.length > 1 ? size * .36 : size * .42,
            fontWeight: FontWeight.w600,
            letterSpacing: 0,
          ),
        ),
      ),
    );
  }
}
