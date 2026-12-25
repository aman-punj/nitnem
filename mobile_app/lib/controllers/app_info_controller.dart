import 'dart:async';
import 'dart:developer';

import 'package:get/get.dart';
import 'package:nitnem/models/app_config_model.dart';
import 'package:nitnem/models/developer_support_model.dart';
import 'package:nitnem/services/app_info_service.dart';
import 'package:nitnem/services/localization_service.dart';
import 'package:package_info_plus/package_info_plus.dart';

class AppInfoController extends GetxController {
  final AppInfoService service;
  final Future<int> Function()? _buildNumberProvider;

  final Rxn<AppConfig> appConfig = Rxn<AppConfig>();
  final Rxn<Menu> menuConfig = Rxn<Menu>();
  final Rxn<DeveloperSupport> developerSupport = Rxn<DeveloperSupport>();
  final RxBool isLoading = false.obs;
  final RxBool isForceUpdateRequired = false.obs;
  final RxBool isMinorUpdateAvailable = false.obs;

  StreamSubscription<AppConfig?>? _appConfigSub;
  int? _cachedLocalBuild;
  int _configSeq = 0;

  AppInfoController({
    required this.service,
    Future<int> Function()? buildNumberProvider,
  }) : _buildNumberProvider = buildNumberProvider;

  @override
  void onInit() {
    super.onInit();
    startListening();
  }

  @override
  void onClose() {
    _appConfigSub?.cancel();
    _appConfigSub = null;
    super.onClose();
  }

  void startListening() {
    if (_appConfigSub != null) return;
    _appConfigSub = service.watchAppInfo().listen(
      (config) {
        _applyAppConfig(config);
      },
      onError: (Object error) {
        log('AppInfoController watchAppInfo error: $error');
      },
    );
  }

  Future<void> _applyAppConfig(AppConfig? config) async {
    final seq = ++_configSeq;
    final localBuild = await _getLocalBuild();
    if (seq != _configSeq) return;
    _setVersionFlags(config, localBuild);
    appConfig.value = config;
    unawaited(LocalizationService.refresh(config?.translations));
  }

  void _setVersionFlags(AppConfig? config, int localBuild) {
    if (config == null) {
      isForceUpdateRequired.value = false;
      isMinorUpdateAvailable.value = false;
      return;
    }
    final forceRequired = config.versions.forceUpdate != null &&
        localBuild < config.versions.forceUpdate!;
    final minorRecommended = !config.maintenance.enabled &&
        !forceRequired &&
        config.versions.minorUpdate != null &&
        localBuild < config.versions.minorUpdate!;

    isForceUpdateRequired.value = forceRequired;
    isMinorUpdateAvailable.value = minorRecommended;
  }

  Future<void> loadAppInfo() async {
    isLoading.value = true;
    startListening();
    final seqBeforeFetch = _configSeq;
    try {
      final results = await Future.wait([
        service.fetchAppInfo(),
        service.fetchMenuSettings(),
        service.fetchDeveloperSupport(),
      ]);
      final fetchedConfig = results[0] as AppConfig?;
      if (fetchedConfig != null && _configSeq == seqBeforeFetch) {
        await _applyAppConfig(fetchedConfig);
      } else {
        final localBuild = await _getLocalBuild();
        _setVersionFlags(appConfig.value, localBuild);
      }
      menuConfig.value = results[1] as Menu?;
      developerSupport.value = results[2] as DeveloperSupport?;
    } finally {
      isLoading.value = false;
    }
  }

  bool get isUnderMaintenance => appConfig.value?.maintenance.enabled ?? false;

  Future<int> _getLocalBuild() async {
    if (_cachedLocalBuild != null) return _cachedLocalBuild!;
    if (_buildNumberProvider != null) {
      _cachedLocalBuild = await _buildNumberProvider();
      return _cachedLocalBuild!;
    }
    final packageInfo = await PackageInfo.fromPlatform();
    _cachedLocalBuild = int.tryParse(packageInfo.buildNumber) ?? 0;
    return _cachedLocalBuild!;
  }

  Future<bool> shouldForceUpdate() async {
    final localBuild = await _getLocalBuild();
    _setVersionFlags(appConfig.value, localBuild);
    return isForceUpdateRequired.value;
  }

  Future<bool> shouldRecommendUpdate() async {
    final localBuild = await _getLocalBuild();
    _setVersionFlags(appConfig.value, localBuild);
    return isMinorUpdateAvailable.value;
  }
}
