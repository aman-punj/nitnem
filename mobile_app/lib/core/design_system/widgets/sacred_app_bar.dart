import 'package:flutter/material.dart';

import '../../../services/localization_service.dart';
import '../tokens/colors.dart';

class SacredDsAppBar extends StatelessWidget implements PreferredSizeWidget {
  const SacredDsAppBar({
    super.key,
    required this.title,
    this.actions,
    this.appBarStyle,
    this.leading,
    this.transparent = false,
  });

  final String title;
  final List<Widget>? actions;
  final TextStyle? appBarStyle;
  final Widget? leading;
  final bool transparent;

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) {
    final c = SacredColors.of(context);
    final appBar = AppBar(
      backgroundColor: Colors.transparent,
      foregroundColor: c.textPrimary,
      leading: leading,
      title: Text(
        title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: appBarStyle ?? TextStyle(
          fontWeight: FontWeight.w600,
          letterSpacing: LocalizationService.languageCode == 'en' ? 0.5 : 0,
        ),
      ),
      centerTitle: true,
      elevation: 0,
      actions: actions,
    );

    if (transparent) return appBar;

    return Container(
      decoration: BoxDecoration(
        color: c.backgroundPrimary,
        border: Border(
          bottom: BorderSide(
            color: c.borderGold.withValues(alpha: 0.1),
            width: 1,
          ),
        ),
      ),
      child: appBar,
    );
  }
}
