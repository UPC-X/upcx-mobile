import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';

import 'core/api/token_store.dart';
import 'core/api/upcx_api.dart';
import 'core/l10n/locale_controller.dart';
import 'core/router/app_router.dart';
import 'core/session/saved_controller.dart';
import 'core/session/session_controller.dart';
import 'core/session/summary_controller.dart';
import 'core/theme/upcx_theme.dart';
import 'features/auth/terms_acceptance_screen.dart';
import 'features/chats/inbox_controller.dart';

class UpcxApp extends StatefulWidget {
  const UpcxApp({
    super.key,
    required this.api,
    required this.tokens,
    this.locales,
  });

  final UpcxApi api;
  final TokenStore tokens;
  final LocaleController? locales;

  @override
  State<UpcxApp> createState() => _UpcxAppState();
}

class _UpcxAppState extends State<UpcxApp> {
  late final locales = widget.locales ?? LocaleController();
  late final session = SessionController(
    api: widget.api,
    tokens: widget.tokens,
  );
  late final saved = SavedController(widget.api);
  late final summary = SummaryController(widget.api);
  late final inbox = InboxController(widget.api, summary: summary);
  late final router = buildRouter(session);
  bool _askingTerms = false;

  @override
  void initState() {
    super.initState();
    locales.addListener(_onLocaleChanged);
    session.addListener(_onSessionChanged);
    router.routerDelegate.addListener(_askTerms);
    unawaited(_restore());
  }

  /// In this order: snapshots are kept per language, so a student reading in
  /// English would otherwise miss theirs on every cold start.
  Future<void> _restore() async {
    await locales.restore();
    if (mounted) await session.restore();
  }

  void _onLocaleChanged() {
    widget.api.language = locales.locale.languageCode == 'en'
        ? 'en-US'
        : 'es-419';
    if (mounted) setState(() {});
  }

  void _onSessionChanged() {
    if (session.status != SessionStatus.signedIn) {
      saved.clear();
      inbox.clear();
      summary.clear();
      _askingTerms = false;
    }
    _askTerms();
  }

  /// Puts the terms in front of the student, on top of whatever they were
  /// doing so nothing they typed is lost. It runs after the router finishes the
  /// current change, and waits for it to leave the access screens.
  void _askTerms() => scheduleMicrotask(() {
    if (!mounted || !session.termsPrompt) return;
    final path = router.routerDelegate.currentConfiguration.uri.path;
    if (path == '/' || path.startsWith('/acceso')) return;
    session.termsPrompt = false;
    if (_askingTerms) return;
    _askingTerms = true;
    unawaited(
      router
          .push<void>(termsAcceptancePath)
          .whenComplete(() => _askingTerms = false),
    );
  });

  @override
  void dispose() {
    locales.removeListener(_onLocaleChanged);
    if (widget.locales == null) locales.dispose();
    session.removeListener(_onSessionChanged);
    router.routerDelegate.removeListener(_askTerms);
    router.dispose();
    saved.dispose();
    inbox.dispose();
    summary.dispose();
    session.dispose();
    widget.api.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MultiProvider(
    providers: [
      Provider<UpcxApi>.value(value: widget.api),
      ChangeNotifierProvider<LocaleController>.value(value: locales),
      ChangeNotifierProvider<SessionController>.value(value: session),
      ChangeNotifierProvider<SavedController>.value(value: saved),
      ChangeNotifierProvider<InboxController>.value(value: inbox),
      ChangeNotifierProvider<SummaryController>.value(value: summary),
    ],
    child: MaterialApp.router(
      title: 'UPC-X',
      debugShowCheckedModeBanner: false,
      locale: locales.locale,
      supportedLocales: const [Locale('es', '419'), Locale('en', 'US')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: buildUpcxTheme(),
      builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.dark,
        child: StreamBuilder<bool>(
          stream: widget.api.warmupChanges,
          initialData: widget.api.warming,
          builder: (context, snapshot) {
            final warming = snapshot.data == true;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (warming)
                  Material(
                    color: const Color(0xfffff3d6),
                    child: SafeArea(
                      bottom: false,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 8,
                        ),
                        child: Semantics(
                          liveRegion: true,
                          child: Text(
                            locales.locale.languageCode == 'en'
                                ? 'Waking up the server…'
                                : 'Despertando el servidor…',
                            style: const TextStyle(fontSize: 13),
                          ),
                        ),
                      ),
                    ),
                  ),
                // The notice already covers the status bar.
                Expanded(
                  child: MediaQuery.removePadding(
                    context: context,
                    removeTop: warming,
                    child: child!,
                  ),
                ),
              ],
            );
          },
        ),
      ),
      routerConfig: router,
    ),
  );
}
