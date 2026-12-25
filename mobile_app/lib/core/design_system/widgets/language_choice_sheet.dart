import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:nitnem/controllers/language_controller.dart';
import 'package:nitnem/core/design_system/tokens/colors.dart';
import 'package:nitnem/core/design_system/tokens/radius.dart';
import 'package:nitnem/core/design_system/tokens/spacing.dart';
import 'package:nitnem/core/design_system/tokens/typography.dart';
import 'package:nitnem/core/design_system/widgets/sacred_button.dart';

/// Asks once which language the app should use. If it is closed without a
/// choice, it is shown again on the next launch.
Future<void> showLanguageChoiceSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    isDismissible: false,
    enableDrag: false,
    builder: (_) => const LanguageChoiceSheet(),
  );
}

/// Written in both languages on purpose, since the user has not chosen yet.
class LanguageChoiceSheet extends StatelessWidget {
  const LanguageChoiceSheet({super.key});

  @override
  Widget build(BuildContext context) {
    final c = SacredColors.of(context);
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: c.surfaceContainerLow,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(SacredRadius.xl),
        ),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            SacredSpacing.md,
            SacredSpacing.xxl,
            SacredSpacing.md,
            SacredSpacing.lg,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.language_rounded, size: 40, color: c.primaryAccent),
              const SizedBox(height: SacredSpacing.md),
              Text(
                'ਐਪ ਦੀ ਭਾਸ਼ਾ ਚੁਣੋ',
                textAlign: TextAlign.center,
                style: SacredTypography.headlineMd
                    .copyWith(color: c.textPrimary),
              ),
              const SizedBox(height: SacredSpacing.xs),
              Text(
                'Choose the app language',
                textAlign: TextAlign.center,
                style:
                    SacredTypography.bodyMd.copyWith(color: c.textSecondary),
              ),
              const SizedBox(height: SacredSpacing.lg),
              for (final entry in LanguageController.appLanguages.entries) ...[
                SacredButton(
                  label: entry.value,
                  fullWidth: true,
                  onPressed: () {
                    Navigator.of(context).pop();
                    Get.find<LanguageController>().setLanguage(entry.key);
                  },
                ),
                const SizedBox(height: SacredSpacing.gutter),
              ],
              Text(
                'ਤੁਸੀਂ ਇਸਨੂੰ ਬਾਅਦ ਵਿੱਚ ਸੈਟਿੰਗਾਂ ਵਿੱਚ ਬਦਲ ਸਕਦੇ ਹੋ।\n'
                'You can change this later in Settings.',
                textAlign: TextAlign.center,
                style: SacredTypography.meta.copyWith(color: c.textSecondary),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
