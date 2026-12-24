import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:cupertino_ui/cupertino_ui.dart'
    show CupertinoLocalizations, DefaultCupertinoLocalizations;

import 'strings.dart';

class SatarkMaterialLocalizations extends DefaultMaterialLocalizations {
  final String language;
  const SatarkMaterialLocalizations(this.language);
  @override
  String get cancelButtonLabel => tr('cancel', language);
  @override
  String get okButtonLabel => tr('continue', language);
  @override
  String get closeButtonTooltip => tr('cancel', language);
  @override
  String get copyButtonLabel => tr('copy', language);
  @override
  String get pasteButtonLabel => tr('paste', language);
  @override
  String get deleteButtonTooltip => tr('delete', language);
  @override
  String get modalBarrierDismissLabel => tr('cancel', language);
  @override
  String get backButtonTooltip => tr('back', language);
}

class SatarkMaterialDelegate
    extends LocalizationsDelegate<MaterialLocalizations> {
  const SatarkMaterialDelegate();
  @override
  bool isSupported(Locale locale) =>
      {'hi', 'mr', 'en'}.contains(locale.languageCode);
  @override
  Future<MaterialLocalizations> load(Locale locale) =>
      SynchronousFuture(SatarkMaterialLocalizations(locale.languageCode));
  @override
  bool shouldReload(SatarkMaterialDelegate old) => false;
}

class SatarkWidgetsDelegate
    extends LocalizationsDelegate<WidgetsLocalizations> {
  const SatarkWidgetsDelegate();
  @override
  bool isSupported(Locale locale) =>
      {'hi', 'mr', 'en'}.contains(locale.languageCode);
  @override
  Future<WidgetsLocalizations> load(Locale locale) =>
      SynchronousFuture(const DefaultWidgetsLocalizations());
  @override
  bool shouldReload(SatarkWidgetsDelegate old) => false;
}

class SatarkCupertinoLocalizations extends DefaultCupertinoLocalizations {
  final String language;
  const SatarkCupertinoLocalizations(this.language);
  @override
  String get copyButtonLabel => tr('copy', language);
  @override
  String get pasteButtonLabel => tr('paste', language);
  @override
  String get cutButtonLabel => tr('cut', language);
  @override
  String get selectAllButtonLabel => tr('select_all', language);
}

class SatarkCupertinoDelegate
    extends LocalizationsDelegate<CupertinoLocalizations> {
  const SatarkCupertinoDelegate();
  @override
  bool isSupported(Locale locale) =>
      {'hi', 'mr', 'en'}.contains(locale.languageCode);
  @override
  Future<CupertinoLocalizations> load(Locale locale) =>
      SynchronousFuture(SatarkCupertinoLocalizations(locale.languageCode));
  @override
  bool shouldReload(SatarkCupertinoDelegate old) => false;
}
