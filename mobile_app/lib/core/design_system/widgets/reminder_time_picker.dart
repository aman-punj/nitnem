import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:nitnem/services/localization_service.dart';

/// The time picker, always on a 12-hour clock like the times in the app.
/// Flutter would otherwise use a 24-hour clock in Punjabi.
Future<TimeOfDay?> showReminderTimePicker(
  BuildContext context,
  TimeOfDay initialTime,
) {
  return showTimePicker(
    context: context,
    initialTime: initialTime,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: false),
      child: Localizations.override(
        context: context,
        delegates: [
          _TwelveHourDelegate(MaterialLocalizations.of(context)),
        ],
        child: child,
      ),
    ),
  );
}

class _TwelveHourDelegate extends LocalizationsDelegate<MaterialLocalizations> {
  const _TwelveHourDelegate(this.base);

  final MaterialLocalizations base;

  @override
  bool isSupported(Locale locale) => true;

  @override
  Future<MaterialLocalizations> load(Locale locale) =>
      SynchronousFuture(_TwelveHourLocalizations(base));

  @override
  bool shouldReload(_TwelveHourDelegate old) => old.base != base;
}

/// The default format is 12-hour. The words come from the app language.
class _TwelveHourLocalizations extends DefaultMaterialLocalizations {
  const _TwelveHourLocalizations(this.base);

  final MaterialLocalizations base;

  @override
  String get anteMeridiemAbbreviation => tr('date.am');
  @override
  String get postMeridiemAbbreviation => tr('date.pm');
  @override
  String get okButtonLabel => base.okButtonLabel;
  @override
  String get cancelButtonLabel => base.cancelButtonLabel;
  @override
  String get timePickerDialHelpText => base.timePickerDialHelpText;
  @override
  String get timePickerInputHelpText => base.timePickerInputHelpText;
  @override
  String get timePickerHourLabel => base.timePickerHourLabel;
  @override
  String get timePickerMinuteLabel => base.timePickerMinuteLabel;
  @override
  String get timePickerHourModeAnnouncement =>
      base.timePickerHourModeAnnouncement;
  @override
  String get timePickerMinuteModeAnnouncement =>
      base.timePickerMinuteModeAnnouncement;
  @override
  String get invalidTimeLabel => base.invalidTimeLabel;
  @override
  String get inputTimeModeButtonLabel => base.inputTimeModeButtonLabel;
  @override
  String get dialModeButtonLabel => base.dialModeButtonLabel;
}
