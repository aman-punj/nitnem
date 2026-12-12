import 'dart:io';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:nitnem/controllers/app_info_controller.dart';
import 'package:nitnem/core/design_system/widgets/sacred_maintenance_sheet.dart';
import 'package:nitnem/core/design_system/widgets/sacred_update_sheet.dart';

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
                            'Maintenance Mode',
                          ),
                          body: _nonEmptyOr(
                            config?.messages.maintenance?.body,
                            'Bani Sagar is temporarily under maintenance.',
                          ),
                          primaryButtonText: _nonEmptyOr(
                            config?.messages.maintenance?.primaryButton,
                            'Close App',
                          ),
                        )
                      : SacredUpdateSheet(
                          title: _nonEmptyOr(
                            config?.messages.forceUpdate?.title,
                            'Update Required',
                          ),
                          body: _nonEmptyOr(
                            config?.messages.forceUpdate?.body,
                            'Please update the app to continue using Bani Sagar.',
                          ),
                          primaryButtonText: _nonEmptyOr(
                            config?.messages.forceUpdate?.primaryButton,
                            'Update App',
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
