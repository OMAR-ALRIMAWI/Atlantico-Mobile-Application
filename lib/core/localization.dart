import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'translations.dart';

enum AppLanguage {
  english('en', 'English'),
  french('fr', 'Français'),
  lingala('ln', 'Lingála'),
  swahili('sw', 'Kiswahili');

  const AppLanguage(this.code, this.nativeName);
  final String code;
  final String nativeName;

  Locale get locale => Locale(code);

  static AppLanguage fromCode(String? code) => values.firstWhere(
    (language) => language.code == code,
    orElse: () => english,
  );
}

final supportedAppLocales = AppLanguage.values
    .map((l) => l.locale)
    .toList(growable: false);

const appLocalizationDelegates = <LocalizationsDelegate<dynamic>>[
  _WithLingalaFallback<MaterialLocalizations>(
    GlobalMaterialLocalizations.delegate,
  ),
  _WithLingalaFallback<CupertinoLocalizations>(
    GlobalCupertinoLocalizations.delegate,
  ),
  _WithLingalaFallback<WidgetsLocalizations>(
    GlobalWidgetsLocalizations.delegate,
  ),
];

// Flutter does not ship framework translations for Lingala.
class _WithLingalaFallback<T> extends LocalizationsDelegate<T> {
  const _WithLingalaFallback(this.delegate);
  final LocalizationsDelegate<T> delegate;

  @override
  bool isSupported(Locale locale) =>
      locale.languageCode == 'ln' || delegate.isSupported(locale);

  @override
  Future<T> load(Locale locale) =>
      delegate.load(locale.languageCode == 'ln' ? const Locale('en') : locale);

  @override
  bool shouldReload(_WithLingalaFallback<T> old) => false;
}

extension AppTranslation on BuildContext {
  String? Function(String?) localizedValidator(
    String? Function(String?) validator,
  ) => (value) {
    final message = validator(value);
    return message == null ? null : tr(message);
  };

  String tr(String message, {Map<String, Object> values = const {}}) {
    final language = AppLanguage.fromCode(
      Localizations.maybeLocaleOf(this)?.languageCode,
    );
    final translated = appTranslations[message];
    final template = switch (language) {
      AppLanguage.english => message,
      AppLanguage.french => translated?.$1 ?? message,
      AppLanguage.lingala => translated?.$2 ?? message,
      AppLanguage.swahili => translated?.$3 ?? message,
    };
    if (values.isEmpty) return template;
    return template.replaceAllMapped(
      RegExp(r'\{([a-zA-Z][a-zA-Z0-9]*)\}'),
      (match) => values[match[1]]?.toString() ?? match[0]!,
    );
  }
}

class UiText extends StatelessWidget {
  const UiText(
    this.message, {
    super.key,
    this.style,
    this.textAlign,
    this.maxLines,
    this.overflow,
  });
  final String message;
  final TextStyle? style;
  final TextAlign? textAlign;
  final int? maxLines;
  final TextOverflow? overflow;

  @override
  Widget build(BuildContext context) => Text(
    context.tr(message),
    style: style,
    textAlign: textAlign,
    maxLines: maxLines,
    overflow: overflow,
  );
}
