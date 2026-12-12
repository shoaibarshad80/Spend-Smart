import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_gradients.dart';

/// The user's profile picture (or initials when none is set).
///
/// Used on the profile header and edit-profile screen so the avatar
/// looks and behaves the same everywhere. [size] is the diameter.
class UserAvatar extends StatelessWidget {
  final String fullName;
  final String avatarUrl;
  final double size;

  const UserAvatar({
    super.key,
    required this.fullName,
    required this.avatarUrl,
    this.size = 68,
  });

  String get _initials {
    final nameParts = fullName.trim().split(RegExp(r'\s+'));
    final base = nameParts.length >= 2
        ? '${nameParts[0][0]}${nameParts[1][0]}'
        : (nameParts.isNotEmpty && nameParts[0].length >= 2
            ? nameParts[0].substring(0, 2)
            : (nameParts.isNotEmpty && nameParts[0].isNotEmpty
                ? nameParts[0][0]
                : '?'));
    return base.toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final url = avatarUrl.trim();
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: AppGradients.primaryButton,
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: AppColors.primaryIndigo.withValues(alpha: 0.3),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      alignment: Alignment.center,
      child: url.isEmpty
          ? Text(
              _initials,
              style: TextStyle(
                color: Colors.white,
                fontSize: size * 0.35,
                fontWeight: FontWeight.w700,
              ),
            )
          : CachedNetworkImage(
              imageUrl: url,
              fit: BoxFit.cover,
              placeholder: (_, __) => const Center(
                child: SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
              errorWidget: (_, __, ___) => Text(
                _initials,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: size * 0.35,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
    );
  }
}
