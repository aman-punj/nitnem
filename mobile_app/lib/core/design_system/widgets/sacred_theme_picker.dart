import 'package:flutter/material.dart';
import 'package:nitnem/services/localization_service.dart';

import '../models/app_tokens.dart';
import '../tokens/colors.dart';
import '../tokens/motion.dart';
import '../tokens/radius.dart';
import '../tokens/typography.dart';

/// Theme choices as wrapping pills, each with a dot in that theme's colours.
class SacredThemePicker extends StatelessWidget {
  const SacredThemePicker({
    super.key,
    required this.selected,
    required this.onSelected,
  });

  final String selected;
  final ValueChanged<String> onSelected;

  static final Map<String, AppTokens?> _themes = {
    'auto': null,
    'light': AppTokens.sacredRadianceLight(),
    'dark': AppTokens.sacredRadianceDark(),
    'green': AppTokens.green(),
    'purple': AppTokens.purple(),
  };

  @override
  Widget build(BuildContext context) {
    final c = SacredColors.of(context);
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: _themes.entries.map((entry) {
        final isSelected = entry.key == selected;
        final tokens = entry.value;
        return Semantics(
          button: true,
          selected: isSelected,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => onSelected(entry.key),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: SacredMotion.normal),
              constraints: const BoxConstraints(minHeight: 44),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: isSelected ? c.primaryAccent : c.surfaceContainerLow,
                borderRadius: BorderRadius.circular(SacredRadius.full),
                border: Border.all(
                  color: isSelected ? c.primaryAccent : c.outlineVariant,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (tokens != null) ...[
                    Container(
                      width: 18,
                      height: 18,
                      decoration: BoxDecoration(
                        color: tokens.background,
                        shape: BoxShape.circle,
                        border: Border.all(color: tokens.primary, width: 3),
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Text(
                    tr('settings.theme.${entry.key}'),
                    style: SacredTypography.bodyMd.copyWith(
                      color: isSelected ? c.onPrimary : c.textSecondary,
                      fontWeight:
                          isSelected ? FontWeight.w600 : FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      }).toList(),
    );
  }
}
