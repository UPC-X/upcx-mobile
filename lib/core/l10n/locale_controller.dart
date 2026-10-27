import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'messages_en.dart';

abstract class LocaleStore {
  Future<String?> read();
  Future<void> write(String language);
}

class SecureLocaleStore implements LocaleStore {
  const SecureLocaleStore();
  static const _storage = FlutterSecureStorage();
  @override
  Future<String?> read() => _storage.read(key: 'locale');
  @override
  Future<void> write(String language) =>
      _storage.write(key: 'locale', value: language);
}

class LocaleController extends ChangeNotifier {
  LocaleController({LocaleStore? store})
    : store = store ?? const SecureLocaleStore();
  final LocaleStore store;
  Locale locale = const Locale('es', '419');
  int _revision = 0;
  bool _disposed = false;
  Future<void> restore() async {
    final revision = _revision;
    try {
      final saved = await store.read();
      if (_disposed || revision != _revision) return;
      await setLanguage(saved ?? 'es', persist: false);
    } catch (_) {
      /* Spanish remains available. */
    }
  }

  Future<void> setLanguage(String language, {bool persist = true}) async {
    if (_disposed) return;
    _revision++;
    locale = language == 'en'
        ? const Locale('en', 'US')
        : const Locale('es', '419');
    currentLanguage = locale.languageCode;
    notifyListeners();
    if (persist) {
      try {
        await store.write(locale.languageCode);
      } catch (_) {
        /* Keep this session's selection. */
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

String currentLanguage = 'es';

/// Only interface copy goes through this function; user content uses Text.
String translate(String source, {String? language}) {
  if ((language ?? currentLanguage) != 'en') return source;
  final exact = englishMessages[source];
  if (exact != null) return exact;
  for (final entry in englishMessages.entries) {
    final names = RegExp(r'\{([a-zA-Z][a-zA-Z0-9_]*)\}')
        .allMatches(entry.key)
        .toList();
    if (names.isEmpty) continue;
    var pattern = '^';
    var end = 0;
    for (final name in names) {
      pattern += RegExp.escape(entry.key.substring(end, name.start));
      pattern += r'([\s\S]*?)';
      end = name.end;
    }
    pattern += '${RegExp.escape(entry.key.substring(end))}\$';
    final match = RegExp(pattern).firstMatch(source);
    if (match != null) {
      var result = entry.value;
      for (var i = 0; i < names.length; i++) {
        result = result.replaceAll(names[i].group(0)!, match.group(i + 1)!);
      }
      return result;
    }
  }
  if (source.contains('\n')) {
    return source
        .split('\n')
        .map((line) => translate(line, language: language))
        .join('\n');
  }
  return source;
}

class UiText extends StatelessWidget {
  const UiText(
    this.data, {
    super.key,
    this.style,
    this.strutStyle,
    this.textAlign,
    this.textDirection,
    this.locale,
    this.softWrap,
    this.overflow,
    this.textScaler,
    this.maxLines,
    this.semanticsLabel,
    this.textWidthBasis,
    this.textHeightBehavior,
    this.selectionColor,
  });
  final String data;
  final TextStyle? style;
  final StrutStyle? strutStyle;
  final TextAlign? textAlign;
  final TextDirection? textDirection;
  final Locale? locale;
  final bool? softWrap;
  final TextOverflow? overflow;
  final TextScaler? textScaler;
  final int? maxLines;
  final String? semanticsLabel;
  final TextWidthBasis? textWidthBasis;
  final TextHeightBehavior? textHeightBehavior;
  final Color? selectionColor;
  @override
  Widget build(BuildContext context) {
    Localizations.localeOf(
      context,
    ); // Rebuild when the application's selected locale changes.
    return Text(
      translate(data),
      style: style,
      strutStyle: strutStyle,
      textAlign: textAlign,
      textDirection: textDirection,
      locale: locale,
      softWrap: softWrap,
      overflow: overflow,
      textScaler: textScaler,
      maxLines: maxLines,
      semanticsLabel: semanticsLabel,
      textWidthBasis: textWidthBasis,
      textHeightBehavior: textHeightBehavior,
      selectionColor: selectionColor,
    );
  }
}

InputDecoration localizedInputDecoration(
  BuildContext context, {
  String? labelText,
  String? hintText,
  String? errorText,
  String? helperText,
  String? counterText,
  String? prefixText,
  Widget? prefixIcon,
  Widget? suffixIcon,
  bool? alignLabelWithHint,
  int? helperMaxLines,
  bool? filled,
  Color? fillColor,
  InputBorder? border,
  InputBorder? enabledBorder,
  InputBorder? focusedBorder,
  EdgeInsetsGeometry? contentPadding,
  bool? isDense,
}) {
  Localizations.localeOf(context);
  String? text(String? value) => value == null ? null : translate(value);
  return InputDecoration(
    labelText: text(labelText),
    hintText: text(hintText),
    errorText: text(errorText),
    helperText: text(helperText),
    counterText: counterText,
    prefixText: prefixText,
    prefixIcon: prefixIcon,
    suffixIcon: suffixIcon,
    alignLabelWithHint: alignLabelWithHint,
    helperMaxLines: helperMaxLines,
    filled: filled,
    fillColor: fillColor,
    border: border,
    enabledBorder: enabledBorder,
    focusedBorder: focusedBorder,
    contentPadding: contentPadding,
    isDense: isDense,
  );
}
