import 'package:flutter/material.dart';
import '../../core/constants/app_colors.dart';

class AppAvatar extends StatelessWidget {
  final String initials;
  final double size;
  final Color? color;
  final String? imageUrl;

  const AppAvatar({
    super.key,
    required this.initials,
    this.size = 36,
    this.color,
    this.imageUrl,
  });

  @override
  Widget build(BuildContext context) {
    final bg = color ?? AppColors.primaryMid;
    final fg = color != null
        ? Colors.white
        : AppColors.primaryDark;

    if (imageUrl != null && imageUrl!.isNotEmpty) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(size),
        child: Image.network(
          imageUrl!,
          width: size,
          height: size,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => _InitialsAvatar(
            initials: initials, size: size, bg: bg, fg: fg,
          ),
        ),
      );
    }

    return _InitialsAvatar(initials: initials, size: size, bg: bg, fg: fg);
  }
}

class _InitialsAvatar extends StatelessWidget {
  final String initials;
  final double size;
  final Color bg;
  final Color fg;

  const _InitialsAvatar({
    required this.initials,
    required this.size,
    required this.bg,
    required this.fg,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: bg,
        shape: BoxShape.circle,
      ),
      alignment: Alignment.center,
      child: Text(
        initials.length > 2 ? initials.substring(0, 2) : initials,
        style: TextStyle(
          color: fg,
          fontSize: size * 0.36,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.5,
        ),
      ),
    );
  }
}
