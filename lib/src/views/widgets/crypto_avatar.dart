import 'package:flutter/material.dart';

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
              color: const Color(0xFF00DC82),
              shape: BoxShape.circle,
              border: Border.all(color: surface, width: 2),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF00DC82).withValues(alpha: 0.5),
                  blurRadius: 5,
                ),
              ],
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
          borderRadius: BorderRadius.circular(size * .32),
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
          borderRadius: BorderRadius.circular(size * .32),
          border: Border.all(color: colors.primary.withValues(alpha: .4)),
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
                colors.primary,
                Color.lerp(colors.primary, colors.tertiary, 0.38) ?? colors.primary,
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(size * .32),
            border: Border.all(color: Colors.white.withValues(alpha: .22)),
            boxShadow: [
              BoxShadow(
                color: colors.primary.withValues(alpha: .28),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          alignment: Alignment.center,
          child: Icon(
            Icons.hub_rounded,
            size: size * .48,
            color: colors.onPrimary,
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
            borderRadius: BorderRadius.circular(size * .32),
            border: Border.all(color: colors.primary.withValues(alpha: .35)),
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

    final colorA = HSLColor.fromAHSL(0.92, hueA.toDouble(), 0.68, 0.44).toColor();
    final colorB = HSLColor.fromAHSL(0.92, hueB.toDouble(), 0.72, 0.33).toColor();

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
          borderRadius: BorderRadius.circular(size * .32),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.24),
            width: 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: colorA.withValues(alpha: 0.28),
              blurRadius: 9,
              offset: const Offset(0, 2.5),
            ),
          ],
        ),
        alignment: Alignment.center,
        child: Text(
          initials,
          style: TextStyle(
            color: Colors.white,
            fontSize: initials.length > 1 ? size * .36 : size * .44,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.5,
          ),
        ),
      ),
    );
  }
}
