import 'dart:io';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:nitnem/controllers/app_info_controller.dart';
import 'package:nitnem/core/design_system/widgets/sacred_maintenance_sheet.dart';
import 'package:nitnem/core/design_system/widgets/sacred_update_sheet.dart';
import 'package:nitnem/services/localization_service.dart';

/// Global overlay that reacts to real-time [AppInfoController] changes so
/// maintenance mode and force updates take effect immediately anywhere in the app.
class OperationalStatusOverlay extends StatelessWidget {
  const OperationalStatusOverlay({super.key});

  String _nonEmptyOr(String? value, String fallback) {
    final trimmed = value?.trim() ?? '';
    return trimmed.isNotEmpty ? trimmed : fallback;
  }

  @override
  Widget build(BuildContext context) {
    if (!Get.isRegistered<AppInfoController>()) {
      return const SizedBox.shrink();
    }

    final controller = Get.find<AppInfoController>();

    return Obx(() {
      final config = controller.appConfig.value;
      final isMaintenance = controller.isUnderMaintenance;
      final isForceUpdate = controller.isForceUpdateRequired.value;

      if (!isMaintenance && !isForceUpdate) {
        return const SizedBox.shrink();
      }

      final storeUrl = Platform.isIOS
          ? config?.storeUrl.ios ?? ''
          : config?.storeUrl.android ?? '';

      return PopScope(
        canPop: false,
        child: Material(
          type: MaterialType.transparency,
          child: Stack(
            children: [
              const Positioned.fill(
                child: ModalBarrier(
                  dismissible: false,
                  color: Colors.black54,
                ),
              ),
              Align(
                alignment: Alignment.bottomCenter,
                child: SafeArea(
                  bottom: false,
                  child: isMaintenance
                      ? SacredMaintenanceSheet(
                          title: _nonEmptyOr(
                            config?.messages.maintenance?.title,
                            tr('status.maintenance_title'),
                          ),
                          body: _nonEmptyOr(
                            config?.messages.maintenance?.body,
                            tr('status.maintenance_body'),
                          ),
                          primaryButtonText: _nonEmptyOr(
                            config?.messages.maintenance?.primaryButton,
                            tr('status.close_app'),
                          ),
                        )
                      : SacredUpdateSheet(
                          title: _nonEmptyOr(
                            config?.messages.forceUpdate?.title,
                            tr('update.required_title'),
                          ),
                          body: _nonEmptyOr(
                            config?.messages.forceUpdate?.body,
                            tr('update.required_body'),
                          ),
                          primaryButtonText: _nonEmptyOr(
                            config?.messages.forceUpdate?.primaryButton,
                            tr('update.app_button'),
                          ),
                          storeUrl: storeUrl,
                        ),
                ),
              ),
            ],
          ),
        ),
      );
    });
  }
}
