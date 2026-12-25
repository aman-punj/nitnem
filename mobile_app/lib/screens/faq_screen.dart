import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:nitnem/controllers/faq_controller.dart';
import 'package:nitnem/core/design_system/tokens/colors.dart';
import 'package:nitnem/core/design_system/tokens/spacing.dart';
import 'package:nitnem/core/design_system/tokens/typography.dart';
import 'package:nitnem/core/design_system/widgets/frosted_settings_card.dart';
import 'package:nitnem/core/design_system/widgets/sacred_app_bar.dart';
import 'package:nitnem/core/design_system/widgets/sacred_button.dart';
import 'package:nitnem/core/design_system/widgets/sacred_loader.dart';
import 'package:nitnem/services/localization_service.dart';
import 'package:nitnem/services/support_service.dart';

class FaqScreen extends StatelessWidget {
  FaqScreen({super.key});

  final FaqController controller = Get.put(
    FaqController(supportService: Get.find<SupportService>()),
    tag: 'faq_controller',
  );

  @override
  Widget build(BuildContext context) {
    final c = SacredColors.of(context);
    return Scaffold(
      backgroundColor: c.backgroundPrimary,
      appBar: SacredDsAppBar(title: tr('faq.title')),
      body: Obx(() {
        if (controller.isLoading.value) {
          return SacredLoader(text: tr('faq.loading'));
        }

        if (controller.hasError.value) {
          return ListView(
            padding: const EdgeInsets.all(SacredSpacing.marginMobile),
            children: [
              FrostedSettingsCard(
                title: tr('faq.title'),
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      SacredSpacing.marginMobile,
                      SacredSpacing.base,
                      SacredSpacing.marginMobile,
                      SacredSpacing.marginMobile,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(tr('faq.load_failed'), style: SacredTypography.bodySm),
                        const SizedBox(height: SacredSpacing.gutter),
                        SacredButton(label: tr('common.retry'), onPressed: controller.load),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          );
        }

        if (controller.items.isEmpty) {
          return ListView(
            padding: const EdgeInsets.all(SacredSpacing.marginMobile),
            children: [
              FrostedSettingsCard(
                title: tr('faq.title'),
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      SacredSpacing.marginMobile,
                      SacredSpacing.base,
                      SacredSpacing.marginMobile,
                      SacredSpacing.marginMobile,
                    ),
                    child: Text(tr('faq.empty'), style: SacredTypography.bodySm),
                  ),
                ],
              ),
            ],
          );
        }

        return ListView(
          padding: const EdgeInsets.all(SacredSpacing.marginMobile),
          children: [
            Padding(
              padding: const EdgeInsets.only(
                left: SacredSpacing.base,
                right: SacredSpacing.base,
                bottom: SacredSpacing.gutter,
              ),
              child: Text(
                tr('faq.intro'),
                style: SacredTypography.meta,
              ),
            ),
            ...controller.items.map(
              (item) => FrostedSettingsCard(
                title: tr('faq.question'),
                children: [
                  Theme(
                    data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                    child: ExpansionTile(
                      tilePadding: const EdgeInsets.symmetric(horizontal: SacredSpacing.marginMobile),
                      childrenPadding: const EdgeInsets.fromLTRB(
                        SacredSpacing.marginMobile,
                        0,
                        SacredSpacing.marginMobile,
                        SacredSpacing.marginMobile,
                      ),
                      title: Text(item.question, style: SacredTypography.bodyMd.copyWith(color: c.textPrimary)),
                      iconColor: c.primaryAccent,
                      collapsedIconColor: c.primaryAccent,
                      children: [
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Text(item.answer, style: SacredTypography.bodySm.copyWith(color: c.textSecondary)),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      }),
    );
  }
}
