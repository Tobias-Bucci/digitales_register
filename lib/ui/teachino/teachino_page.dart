// Copyright (C) 2026 Tobias Bucci
//
// This file is part of digitales_register.
//
// digitales_register is free software: you can redistribute it and/or modify
// it under the terms of the GNU General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.
//
// digitales_register is distributed in the hope that it will be useful,
// but WITHOUT ANY WARRANTY; without even the implied warranty of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
// GNU General Public License for more details.
//
// You should have received a copy of the GNU General Public License
// along with digitales_register.  If not, see <http://www.gnu.org/licenses/>.

// Teachino's own website, opened from Extras (new design) or the sidebar
// (legacy design). The app signs the student in; everything else is the
// website's. Where the platform has no web view, the website opens in the
// browser instead.
//
// The page can always be left: the close button of its header leaves at
// once, and back (the header's back button, the system's back button or
// gesture, Escape) first goes back in the website and then leaves.

import 'dart:async';

import 'package:dr/diagnostics_service.dart';
import 'package:dr/i18n/app_localizations.dart';
import 'package:dr/middleware/middleware.dart' show StaleSessionException;
import 'package:dr/teachino/teachino_api.dart';
import 'package:dr/teachino/teachino_navigation.dart';
import 'package:dr/teachino/teachino_web_data.dart';
import 'package:dr/ui/animated_linear_progress_indicator.dart';
import 'package:dr/ui/dashboard_app_header.dart';
import 'package:dr/ui/glass_page.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:responsive_scaffold/responsive_scaffold.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';
import 'package:webview_flutter_wkwebview/webview_flutter_wkwebview.dart';

/// Signs the student in to Teachino and returns the one-time address that
/// opens the website signed in. Fails with a [TeachinoException], or with
/// [StaleSessionException] once the app has left the account.
typedef TeachinoSignIn = Future<Uri> Function();

/// Opens a checked address in the app the system chooses; false if none
/// could.
typedef TeachinoExternalOpener = Future<bool> Function(Uri uri);

/// Teachino: the website in the app where the platform has a web view, a
/// page that opens it in the browser elsewhere.
class TeachinoPage extends StatelessWidget {
  const TeachinoPage({
    super.key,
    required this.signIn,
    required this.registerBase,
    required this.openExternal,
    this.inApp,
  });

  final TeachinoSignIn signIn;

  /// `{base}/v2/` of the account's register: its login page means that
  /// Teachino's session ended.
  final Uri registerBase;
  final TeachinoExternalOpener openExternal;

  /// Null follows [teachinoInAppSupported].
  final bool? inApp;

  @override
  Widget build(BuildContext context) => inApp ?? teachinoInAppSupported
      ? TeachinoWebPage(
          signIn: signIn,
          registerBase: registerBase,
          openExternal: openExternal,
        )
      : TeachinoBrowserPage(signIn: signIn, openExternal: openExternal);
}

/// A button of the header, in the style of the design.
@immutable
class _HeaderAction {
  const _HeaderAction({
    required this.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final Key key;
  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;
}

/// The frame of both Teachino pages: the header with the close button and
/// the [actions], in the new design or the legacy one.
class _TeachinoFrame extends StatelessWidget {
  const _TeachinoFrame({
    required this.loading,
    required this.actions,
    required this.onClose,
    required this.body,
  });

  final bool loading;
  final List<_HeaderAction> actions;
  final VoidCallback onClose;
  final Widget body;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final all = [
      ...actions,
      _HeaderAction(
        key: const Key('teachino-close'),
        icon: Icons.close_rounded,
        tooltip: l10n.text('teachino.close'),
        onPressed: onClose,
      ),
    ];
    final title = l10n.text('teachino.title');
    if (ResponsiveNavigationScope.isActive(context)) {
      return GlassPage(
        loading: loading,
        // The web view keeps its own place below the header and above the
        // navigation bar: nothing of the app is drawn over it.
        scrolls: false,
        header: GlassPageHeader(
          surfaceKey: const Key('teachino-app-header'),
          titleKey: const Key('teachino-header-title'),
          title: title,
          floatingMaxWidth:
              glassHeaderFloatingWidth(MediaQuery.sizeOf(context).width),
          actions: [
            for (final action in all)
              HeaderDiscButton(
                key: action.key,
                tooltip: action.tooltip,
                icon: action.icon,
                onPressed: action.onPressed,
              ),
          ],
        ),
        body: body,
      );
    }
    return Scaffold(
      appBar: ResponsiveAppBar(
        title: Text(
          title,
          key: const Key('teachino-header-title'),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          for (final action in all)
            IconButton(
              key: action.key,
              tooltip: action.tooltip,
              icon: Icon(action.icon),
              onPressed: action.onPressed,
            ),
        ],
      ),
      // Only positioned children: the stack takes the whole body.
      body: Stack(
        children: [
          Positioned.fill(child: body),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: AnimatedLinearProgressIndicator(show: loading),
          ),
        ],
      ),
    );
  }
}

/// Why the website could not be shown, as fixed texts: neither the error
/// nor an address is ever shown, since they may hold a code.
({IconData icon, String title, String body, bool retry}) _failureTexts(
  Object failure,
) =>
    switch (failure) {
      TeachinoNotAvailableException() => (
          icon: Icons.school_outlined,
          title: 'teachino.notAvailable.title',
          body: 'teachino.notAvailable.body',
          retry: false,
        ),
      TeachinoNetworkException(isTimeout: true) || _PageFailure.timeout => (
          icon: Icons.wifi_off_rounded,
          title: 'offline.title',
          body: 'teachino.error.timeout',
          retry: true,
        ),
      TeachinoNetworkException() || _PageFailure.network => (
          icon: Icons.wifi_off_rounded,
          title: 'offline.title',
          body: 'teachino.error.network',
          retry: true,
        ),
      TeachinoRegisterException() => (
          icon: Icons.sync_problem_rounded,
          title: 'teachino.error.title',
          body: 'teachino.error.register',
          retry: true,
        ),
      TeachinoAuthException() => (
          icon: Icons.lock_outline_rounded,
          title: 'teachino.error.title',
          body: 'teachino.error.session',
          retry: true,
        ),
      _PageFailure.page => (
          icon: Icons.error_outline_rounded,
          title: 'teachino.error.title',
          body: 'teachino.error.page',
          retry: true,
        ),
      _ => (
          icon: Icons.error_outline_rounded,
          title: 'teachino.error.title',
          body: 'teachino.error.unexpected',
          retry: true,
        ),
    };

/// A failure of the web view itself.
enum _PageFailure { network, timeout, page }

/// A state of the page with an optional button: a glass card in the new
/// design, the plain message of the legacy pages in the legacy one.
class _StateMessage extends StatelessWidget {
  const _StateMessage({
    super.key,
    required this.icon,
    required this.title,
    required this.body,
    this.actionLabel,
    this.actionIcon = Icons.refresh_rounded,
    this.onAction,
  });

  final IconData icon;
  final String title, body;
  final String? actionLabel;
  final IconData actionIcon;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final actionLabel = this.actionLabel;
    if (ResponsiveNavigationScope.isActive(context)) {
      return GlassStateCard(
        icon: icon,
        title: title,
        body: body,
        actionLabel: actionLabel,
        actionIcon: actionIcon,
        onAction: onAction,
      );
    }
    final theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 48, color: theme.colorScheme.primary),
              const SizedBox(height: 16),
              Text(
                title,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              Text(body, textAlign: TextAlign.center),
              if (actionLabel != null) ...[
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: onAction,
                  icon: Icon(actionIcon),
                  label: Text(actionLabel),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// The failure, with a button to try again where that can help. It covers
/// the web view, which may show the browser's own error page.
class _FailureCard extends StatelessWidget {
  const _FailureCard({required this.failure, required this.onRetry});

  final Object failure;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final texts = _failureTexts(failure);
    return ColoredBox(
      color: Theme.of(context).colorScheme.surface,
      child: _StateMessage(
        key: const Key('teachino-error'),
        icon: texts.icon,
        title: l10n.text(texts.title),
        body: l10n.text(texts.body),
        actionLabel: texts.retry ? l10n.text('common.retry') : null,
        onAction: texts.retry ? onRetry : null,
      ),
    );
  }
}

/// Leaves the Teachino page, whatever the website could still go back to.
void _leave(BuildContext context) {
  final navigator = Navigator.of(context);
  // pop, unlike maybePop, does not ask the PopScope of the page.
  if (navigator.canPop()) navigator.pop();
}

/// Error codes of WebKit that only say a load was replaced or refused by the
/// app (NSURLErrorCancelled, WebKitErrorFrameLoadInterruptedByPolicyChange).
const _appleCancelledCodes = {-999, 102};

/// The Teachino website in a web view.
class TeachinoWebPage extends StatefulWidget {
  const TeachinoWebPage({
    super.key,
    required this.signIn,
    required this.registerBase,
    required this.openExternal,
    this.loadTimeout = const Duration(seconds: 30),
    this.reauthenticationInterval = const Duration(minutes: 1),
  });

  final TeachinoSignIn signIn;
  final Uri registerBase;
  final TeachinoExternalOpener openExternal;

  /// How long the first page of a sign-in may take before it counts as
  /// failed.
  final Duration loadTimeout;

  /// The website sends the user to the register when its session ends, and
  /// the app signs in again. Within this time a second time counts as
  /// refused, so a rejected sign-in cannot loop.
  final Duration reauthenticationInterval;

  @override
  State<TeachinoWebPage> createState() => _TeachinoWebPageState();
}

enum _Phase { signingIn, loading, shown, failed }

class _TeachinoWebPageState extends State<TeachinoWebPage> {
  late final WebViewController _controller;
  var _phase = _Phase.signingIn;
  Object? _failure;
  var _pageLoading = false;
  var _canGoBack = false;
  var _openingBrowser = false;

  /// Counts the sign-ins, so that a late answer of an earlier one is dropped.
  var _attempt = 0;
  Timer? _timeout;
  DateTime? _lastReauthentication;

  bool get _isApple =>
      defaultTargetPlatform == TargetPlatform.iOS ||
      defaultTargetPlatform == TargetPlatform.macOS;

  @override
  void initState() {
    super.initState();
    markTeachinoWebViewUsed();
    _controller = WebViewController();
    unawaited(_setUp());
  }

  Future<void> _setUp() async {
    try {
      await _controller.setJavaScriptMode(JavaScriptMode.unrestricted);
      await _controller.setNavigationDelegate(NavigationDelegate(
        onNavigationRequest: _onNavigationRequest,
        onPageStarted: (_) => _update(() => _pageLoading = true),
        onPageFinished: (_) => _onPageFinished(),
        onUrlChange: (_) => unawaited(_refreshCanGoBack()),
        onWebResourceError: _onWebResourceError,
      ));
      final platform = _controller.platform;
      if (platform is AndroidWebViewController) {
        await platform.setOnShowFileSelector(_pickFiles);
      } else if (platform is WebKitWebViewController) {
        // Swiping from the edge goes back in the website, as in Safari.
        await platform.setAllowsBackForwardNavigationGestures(true);
      }
    } catch (error, stack) {
      diagnostics.report(error, stack, DiagnosticError.caught);
      if (!mounted) return;
      setState(() {
        _phase = _Phase.failed;
        _failure = _PageFailure.page;
      });
      return;
    }
    await _start(clearFirst: true);
  }

  @override
  void dispose() {
    _timeout?.cancel();
    _attempt++;
    // The session of this visit goes with it.
    unawaited(_clear());
    super.dispose();
  }

  void _update(VoidCallback change) {
    if (mounted) setState(change);
  }

  /// Wipes the web view; false (and reported) if that failed.
  Future<bool> _clear() async {
    try {
      await clearTeachinoWebData(controller: _controller);
      return true;
    } catch (error, stack) {
      diagnostics.report(error, stack, DiagnosticError.storage);
      return false;
    }
  }

  /// Signs in and loads the website. [clearFirst] wipes what the web view
  /// kept from earlier visits, which may be another account's.
  Future<void> _start({required bool clearFirst}) async {
    final attempt = ++_attempt;
    _timeout?.cancel();
    _update(() {
      _phase = _Phase.signingIn;
      _failure = null;
    });
    try {
      // Without a clean web view, nothing is loaded: it may still hold the
      // session of another account.
      if (clearFirst && !await _clear()) {
        if (mounted && attempt == _attempt) _fail(_PageFailure.page);
        return;
      }
      final url = await widget.signIn();
      if (!mounted || attempt != _attempt) return;
      setState(() => _phase = _Phase.loading);
      _timeout = Timer(widget.loadTimeout, () {
        if (attempt == _attempt && _phase == _Phase.loading) {
          _fail(_PageFailure.timeout);
        }
      });
      await _controller.loadRequest(url);
    } on StaleSessionException {
      // The app left the account; it closes this page itself.
      return;
    } catch (error, stack) {
      if (!mounted || attempt != _attempt) return;
      if (error is! TeachinoException) {
        diagnostics.report(error, stack, DiagnosticError.caught);
      }
      _fail(error);
    }
  }

  void _fail(Object failure) {
    _timeout?.cancel();
    _update(() {
      _phase = _Phase.failed;
      _failure = failure;
      _pageLoading = false;
    });
  }

  void _retry() => unawaited(_start(clearFirst: false));

  void _onPageFinished() {
    if (!mounted) return;
    setState(() {
      _pageLoading = false;
      if (_phase == _Phase.loading) {
        _timeout?.cancel();
        _phase = _Phase.shown;
      }
    });
    unawaited(_refreshCanGoBack());
  }

  Future<void> _refreshCanGoBack() async {
    try {
      final canGoBack = await _controller.canGoBack();
      _update(() => _canGoBack = canGoBack);
    } catch (_) {
      // The web view is gone; back then leaves the page.
      _update(() => _canGoBack = false);
    }
  }

  void _onWebResourceError(WebResourceError error) {
    if (error.isForMainFrame == false) return;
    if (_isApple && _appleCancelledCodes.contains(error.errorCode)) return;
    if (_phase != _Phase.loading && _phase != _Phase.shown) return;
    _fail(switch (error.errorType) {
      WebResourceErrorType.timeout => _PageFailure.timeout,
      WebResourceErrorType.hostLookup ||
      WebResourceErrorType.connect ||
      WebResourceErrorType.io =>
        _PageFailure.network,
      _ => _PageFailure.page,
    });
  }

  FutureOr<NavigationDecision> _onNavigationRequest(NavigationRequest request) {
    // Frames inside a page of Teachino, such as embedded videos, stay its
    // business; only the page itself is held to Teachino.
    if (!request.isMainFrame) return NavigationDecision.navigate;
    final uri = Uri.tryParse(request.url);
    if (uri == null) return NavigationDecision.prevent;
    switch (
        classifyTeachinoNavigation(uri, registerBase: widget.registerBase)) {
      case TeachinoNavigation.inApp:
        return NavigationDecision.navigate;
      case TeachinoNavigation.file:
        if (_isApple) return NavigationDecision.navigate;
        unawaited(_openExternal(uri));
        return NavigationDecision.prevent;
      case TeachinoNavigation.reauthenticate:
        unawaited(_reauthenticate());
        return NavigationDecision.prevent;
      case TeachinoNavigation.external:
        unawaited(_openExternal(uri));
        return NavigationDecision.prevent;
      case TeachinoNavigation.blocked:
        return NavigationDecision.prevent;
    }
  }

  /// Teachino's session ended: once a minute the app signs in again on its
  /// own, a second time in that minute counts as refused.
  Future<void> _reauthenticate() async {
    final now = DateTime.now();
    final last = _lastReauthentication;
    if (last != null &&
        now.difference(last) < widget.reauthenticationInterval) {
      _fail(const TeachinoAuthException(null));
      return;
    }
    _lastReauthentication = now;
    await _start(clearFirst: false);
  }

  Future<void> _openExternal(Uri uri) async {
    final opened = await widget.openExternal(uri);
    if (opened || !mounted) return;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(
      content: Text(context.l10n.text('teachino.externalFailed')),
    ));
  }

  /// Opens Teachino in the browser, signed in anew: the address of the page
  /// shown may hold a code of this visit, so it is not handed on.
  Future<void> _openInBrowser() async {
    if (_openingBrowser) return;
    setState(() => _openingBrowser = true);
    try {
      final url = await widget.signIn();
      if (!mounted) return;
      await _openExternal(url);
    } on StaleSessionException {
      return;
    } catch (error) {
      if (!mounted) return;
      final texts = _failureTexts(error);
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(
        content: Text(context.l10n.text(texts.body)),
      ));
    } finally {
      _update(() => _openingBrowser = false);
    }
  }

  void _reload() {
    // A sign-in is under way already.
    if (_phase == _Phase.signingIn) return;
    if (_phase == _Phase.failed) {
      _retry();
      return;
    }
    unawaited(_controller.reload().catchError((Object _) {}));
  }

  /// Back: a page back in the website, or out of Teachino.
  Future<void> _back() async {
    var canGoBack = false;
    if (_phase == _Phase.shown || _phase == _Phase.loading) {
      try {
        canGoBack = await _controller.canGoBack();
      } catch (_) {}
    }
    if (!mounted) return;
    if (canGoBack) {
      await _controller.goBack();
    } else {
      _leave(context);
    }
  }

  Future<List<String>> _pickFiles(FileSelectorParams params) async {
    try {
      final result = await FilePicker.pickFiles(
        allowMultiple: params.mode == FileSelectorMode.openMultiple,
      );
      return [
        for (final file in result?.files ?? const <PlatformFile>[])
          if (file.path case final path?) Uri.file(path).toString(),
      ];
    } catch (error, stack) {
      diagnostics.report(error, stack, DiagnosticError.caught);
      return const [];
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final failure = _failure;
    final interceptBack =
        _canGoBack && (_phase == _Phase.shown || _phase == _Phase.loading);
    return PopScope<Object?>(
      canPop: !interceptBack,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_back());
      },
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.escape): () =>
              unawaited(_back()),
        },
        child: Focus(
          autofocus: true,
          child: _TeachinoFrame(
            loading: _phase == _Phase.signingIn ||
                _phase == _Phase.loading ||
                _pageLoading,
            onClose: () => _leave(context),
            actions: [
              _HeaderAction(
                key: const Key('teachino-reload'),
                icon: Icons.refresh_rounded,
                tooltip: l10n.text('teachino.reload'),
                onPressed: _reload,
              ),
              _HeaderAction(
                key: const Key('teachino-open-in-browser'),
                icon: Icons.open_in_new_rounded,
                tooltip: l10n.text('teachino.openInBrowser'),
                onPressed: () => unawaited(_openInBrowser()),
              ),
            ],
            body: Stack(
              children: [
                // Nothing is shown before the web view was cleared and the
                // sign-in started loading.
                if (_phase != _Phase.signingIn)
                  Positioned.fill(
                    child: WebViewWidget(
                      key: const Key('teachino-web-view'),
                      controller: _controller,
                    ),
                  ),
                if (failure != null && _phase == _Phase.failed)
                  Positioned.fill(
                    child: _FailureCard(failure: failure, onRetry: _retry),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Teachino on a platform without a web view: the app signs in and opens the
/// website in the browser, after it told what that means for the sign-in.
class TeachinoBrowserPage extends StatefulWidget {
  const TeachinoBrowserPage({
    super.key,
    required this.signIn,
    required this.openExternal,
  });

  final TeachinoSignIn signIn;
  final TeachinoExternalOpener openExternal;

  @override
  State<TeachinoBrowserPage> createState() => _TeachinoBrowserPageState();
}

class _TeachinoBrowserPageState extends State<TeachinoBrowserPage> {
  var _opening = false;
  Object? _failure;

  Future<void> _open() async {
    if (_opening) return;
    setState(() {
      _opening = true;
      _failure = null;
    });
    try {
      final url = await widget.signIn();
      final opened = await widget.openExternal(url);
      if (!opened) throw const _BrowserUnavailable();
    } on StaleSessionException {
      return;
    } catch (error, stack) {
      if (error is! TeachinoException && error is! _BrowserUnavailable) {
        diagnostics.report(error, stack, DiagnosticError.caught);
      }
      _update(() => _failure = error);
    } finally {
      _update(() => _opening = false);
    }
  }

  void _update(VoidCallback change) {
    if (mounted) setState(change);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final failure = _failure;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () => _leave(context),
      },
      child: Focus(
        autofocus: true,
        child: _TeachinoFrame(
          loading: _opening,
          onClose: () => _leave(context),
          actions: const [],
          body: failure != null
              ? _StateMessage(
                  key: const Key('teachino-error'),
                  icon: failure is _BrowserUnavailable
                      ? Icons.open_in_new_off_rounded
                      : _failureTexts(failure).icon,
                  title: l10n.text(failure is _BrowserUnavailable
                      ? 'teachino.error.title'
                      : _failureTexts(failure).title),
                  body: l10n.text(failure is _BrowserUnavailable
                      ? 'teachino.externalFailed'
                      : _failureTexts(failure).body),
                  actionLabel: l10n.text('common.retry'),
                  onAction: _opening ? null : () => unawaited(_open()),
                )
              : _StateMessage(
                  key: const Key('teachino-browser'),
                  icon: Icons.open_in_browser_rounded,
                  title: l10n.text('teachino.browser.title'),
                  body: l10n.text('teachino.browser.body'),
                  actionLabel: l10n.text('teachino.browser.open'),
                  actionIcon: Icons.open_in_new_rounded,
                  onAction: _opening ? null : () => unawaited(_open()),
                ),
        ),
      ),
    );
  }
}

/// The system found no app for the address.
class _BrowserUnavailable implements Exception {
  const _BrowserUnavailable();
}
