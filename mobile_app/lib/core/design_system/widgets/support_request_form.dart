import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:nitnem/controllers/support_form_controller.dart';
import 'package:nitnem/core/design_system/tokens/colors.dart';
import 'package:nitnem/core/design_system/tokens/radius.dart';
import 'package:nitnem/core/design_system/tokens/spacing.dart';
import 'package:nitnem/core/design_system/tokens/typography.dart';
import 'package:nitnem/core/design_system/widgets/frosted_settings_card.dart';
import 'package:nitnem/core/design_system/widgets/sacred_app_sheet.dart';
import 'package:nitnem/core/design_system/widgets/sacred_button.dart';
import 'package:nitnem/services/localization_service.dart';

class SupportRequestForm extends StatelessWidget {
  const SupportRequestForm({super.key, required this.controller, this.trailingAction});

  final SupportFormController controller;
  final Widget? trailingAction;

  InputDecoration _decoration(String hint, SacredColors c) {
    return InputDecoration(
      hintText: hint,
      hintStyle: SacredTypography.bodySm.copyWith(color: c.textSecondary),
      filled: true,
      fillColor: c.surfaceContainerLow,
      contentPadding: const EdgeInsets.all(SacredSpacing.gutter),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(SacredRadius.md),
        borderSide: BorderSide(color: c.borderGold.withValues(alpha: 0.3)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(SacredRadius.md),
        borderSide: BorderSide(color: c.borderGold.withValues(alpha: 0.2)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(SacredRadius.md),
        borderSide: BorderSide(color: c.primaryAccent),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = SacredColors.of(context);
    return ListView(
      padding: const EdgeInsets.symmetric(
        horizontal: SacredSpacing.marginMobile,
        vertical: SacredSpacing.sm,
      ),
      children: [
        FrostedSettingsCard(
          title: controller.pageTitle.toUpperCase(),
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: SacredSpacing.marginMobile),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: SacredSpacing.base),
                  Text(
                    controller.type == SupportRequestType.feedback
                        ? tr('feedback.intro')
                        : tr('report.intro'),
                    style: SacredTypography.meta.copyWith(color: c.textSecondary),
                  ),
                  const SizedBox(height: SacredSpacing.gutter),
                  TextField(
                    controller: controller.titleController,
                    style: SacredTypography.bodyMd.copyWith(color: c.textPrimary),
                    decoration: _decoration(tr('support.title_hint'), c),
                  ),
                  const SizedBox(height: SacredSpacing.gutter),
                  TextField(
                    controller: controller.messageController,
                    maxLines: 7,
                    style: SacredTypography.bodyMd.copyWith(color: c.textPrimary),
                    decoration: _decoration(tr('support.message_hint'), c),
                  ),
                  const SizedBox(height: SacredSpacing.gutter),
                  TextField(
                    controller: controller.emailController,
                    style: SacredTypography.bodyMd.copyWith(color: c.textPrimary),
                    keyboardType: TextInputType.emailAddress,
                    decoration: _decoration(tr('support.email_hint'), c),
                  ),
                  const SizedBox(height: SacredSpacing.gutter),
                  Obx(() => SacredButton(
                        label: controller.isSubmitting.value
                            ? tr('support.submitting')
                            : tr('support.submit'),
                        fullWidth: true,
                        onPressed: controller.isSubmitting.value
                            ? null
                            : () async {
                                final success = await controller.submit();
                                if (!success) return;
                                await showModalBottomSheet<void>(
                                  context: context,
                                  backgroundColor: Colors.transparent,
                                  isScrollControlled: true,
                                  builder: (sheetContext) => SacredAppSheet(
                                    title: tr('support.submitted_title'),
                                    body: controller.type == SupportRequestType.feedback
                                        ? tr('feedback.received')
                                        : tr('report.received'),
                                    primaryButtonText: tr('common.done'),
                                    onPrimaryPressed: () {
                                      Navigator.of(sheetContext).pop();
                                      Get.back();
                                    },
                                  ),
                                );
                              },
                      )),
                  if (trailingAction != null) ...[
                    const SizedBox(height: SacredSpacing.gutter),
                    trailingAction!,
                  ],
                  const SizedBox(height: SacredSpacing.marginMobile),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }
}
