import 'package:flutter/material.dart';
import 'package:nitnem/services/localization_service.dart';

enum SettingsSection {
  appearance('settings.section.appearance'),
  notifications('settings.section.notifications'),
  storage('settings.section.storage'),
  experience('settings.section.experience'),
  support('settings.section.support');

  final String titleKey;

  const SettingsSection(this.titleKey);

  /// In the app language.
  String get title => tr(titleKey);
}

enum SettingsItemType {
  navigation,
  toggle,
  segmented,
  slider,
  action,
}

enum DrawerMenuItem {
  theme(
    id: 'theme',
    titleKey: 'settings.item.theme',
    icon: Icons.palette,
    iconAsset: 'assets/icons/ic_theme.svg',
    section: SettingsSection.appearance,
    itemType: SettingsItemType.navigation,
  ),
  language(
    id: 'language',
    titleKey: 'settings.item.language',
    icon: Icons.language,
    iconAsset: 'assets/icons/ic_language.svg',
    section: SettingsSection.appearance,
    itemType: SettingsItemType.navigation,
  ),
  typography(
    id: 'typography',
    titleKey: 'settings.item.typography',
    icon: Icons.format_size,
    iconAsset: 'assets/icons/ic_fontsize.svg',
    section: SettingsSection.appearance,
    itemType: SettingsItemType.slider,
  ),
  notifications(
    id: 'notifications',
    titleKey: 'settings.item.notifications',
    icon: Icons.notifications,
    iconAsset: 'assets/icons/ic_bell.svg',
    section: SettingsSection.notifications,
    itemType: SettingsItemType.navigation,
  ),
  clear_cache(
    id: 'clear_cache',
    titleKey: 'settings.item.clear_cache',
    icon: Icons.delete_outline,
    iconAsset: 'assets/icons/ic_storage.svg',
    section: SettingsSection.storage,
    itemType: SettingsItemType.action,
  ),
  keep_awake(
    id: 'keep_awake',
    titleKey: 'settings.item.keep_awake',
    icon: Icons.visibility,
    iconAsset: 'assets/icons/ic_lock.svg',
    section: SettingsSection.experience,
    itemType: SettingsItemType.toggle,
  ),
  share(
    id: 'share',
    titleKey: 'settings.item.share',
    icon: Icons.share,
    section: SettingsSection.support,
    itemType: SettingsItemType.action,
  ),
  support_dev(
    id: 'support_dev',
    titleKey: 'settings.item.support_dev',
    icon: Icons.volunteer_activism,
    section: SettingsSection.support,
    itemType: SettingsItemType.navigation,
  ),
  feedback(
    id: 'feedback',
    titleKey: 'settings.item.feedback',
    icon: Icons.feedback,
    iconAsset: 'assets/icons/ic_quote.svg',
    section: SettingsSection.support,
    itemType: SettingsItemType.navigation,
  ),
  faq(
    id: 'faq',
    titleKey: 'settings.item.faq',
    icon: Icons.help_outline,
    iconAsset: 'assets/icons/ic_faq.svg',
    section: SettingsSection.support,
    itemType: SettingsItemType.navigation,
  ),
  privacy_policy(
    id: 'privacy_policy',
    titleKey: 'settings.item.privacy_policy',
    icon: Icons.privacy_tip,
    iconAsset: 'assets/icons/ic_hukamnama.svg',
    section: SettingsSection.support,
    itemType: SettingsItemType.navigation,
  );

  final String id;
  final String titleKey;
  final IconData icon;
  final String? iconAsset;
  final SettingsSection section;
  final SettingsItemType itemType;

  const DrawerMenuItem({
    required this.id,
    required this.titleKey,
    required this.icon,
    this.iconAsset,
    required this.section,
    required this.itemType,
  });

  /// In the app language.
  String get title => tr(titleKey);
}
