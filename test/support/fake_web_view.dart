// A web view for widget tests: it records what the app asks of it and lets
// the test play the website (navigations, page loads, errors, history).
// Set it with `WebViewPlatform.instance = FakeWebViewPlatform()`.

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:webview_flutter_platform_interface/webview_flutter_platform_interface.dart';

class FakeWebViewPlatform extends WebViewPlatform {
  final controllers = <FakeWebViewController>[];
  int cookieClears = 0;

  FakeWebViewController get controller => controllers.last;

  @override
  PlatformWebViewController createPlatformWebViewController(
    PlatformWebViewControllerCreationParams params,
  ) {
    final controller = FakeWebViewController(params);
    controllers.add(controller);
    return controller;
  }

  @override
  PlatformNavigationDelegate createPlatformNavigationDelegate(
    PlatformNavigationDelegateCreationParams params,
  ) =>
      FakeNavigationDelegate(params);

  @override
  PlatformWebViewWidget createPlatformWebViewWidget(
    PlatformWebViewWidgetCreationParams params,
  ) =>
      _FakeWebViewWidget(params);

  @override
  PlatformWebViewCookieManager createPlatformCookieManager(
    PlatformWebViewCookieManagerCreationParams params,
  ) =>
      _FakeCookieManager(params, this);
}

class FakeNavigationDelegate extends PlatformNavigationDelegate {
  FakeNavigationDelegate(super.params) : super.implementation();

  NavigationRequestCallback? onNavigationRequest;
  PageEventCallback? onPageStarted;
  PageEventCallback? onPageFinished;
  WebResourceErrorCallback? onWebResourceError;
  UrlChangeCallback? onUrlChange;

  @override
  Future<void> setOnNavigationRequest(
          NavigationRequestCallback callback) async =>
      onNavigationRequest = callback;

  @override
  Future<void> setOnPageStarted(PageEventCallback callback) async =>
      onPageStarted = callback;

  @override
  Future<void> setOnPageFinished(PageEventCallback callback) async =>
      onPageFinished = callback;

  @override
  Future<void> setOnWebResourceError(WebResourceErrorCallback callback) async =>
      onWebResourceError = callback;

  @override
  Future<void> setOnUrlChange(UrlChangeCallback callback) async =>
      onUrlChange = callback;
}

class FakeWebViewController extends PlatformWebViewController {
  FakeWebViewController(super.params) : super.implementation();

  FakeNavigationDelegate? delegate;
  JavaScriptMode? javaScriptMode;

  /// The addresses the app loaded itself, in order.
  final loaded = <Uri>[];

  /// The pages of the website's history; the last one is shown.
  final history = <String>[];
  int goBacks = 0;
  int reloads = 0;
  int cacheClears = 0;
  int storageClears = 0;

  /// The app asks the "website" whether it may go to [url]; true if the app
  /// let it.
  Future<bool> navigate(String url, {bool isMainFrame = true}) async {
    final decision = await delegate!.onNavigationRequest!(
      NavigationRequest(url: url, isMainFrame: isMainFrame),
    );
    return decision == NavigationDecision.navigate;
  }

  /// The website shows [url] as a new page of its history.
  Future<void> show(String url) async {
    history.add(url);
    delegate?.onPageStarted?.call(url);
    delegate?.onUrlChange?.call(UrlChange(url: url));
    delegate?.onPageFinished?.call(url);
  }

  void fail(WebResourceErrorType type, {bool? isForMainFrame = true}) {
    delegate?.onWebResourceError?.call(WebResourceError(
      errorCode: -2,
      description: 'test',
      errorType: type,
      isForMainFrame: isForMainFrame,
    ));
  }

  @override
  Future<void> setJavaScriptMode(JavaScriptMode javaScriptMode) async =>
      this.javaScriptMode = javaScriptMode;

  @override
  Future<void> setPlatformNavigationDelegate(
    PlatformNavigationDelegate handler,
  ) async =>
      delegate = handler as FakeNavigationDelegate;

  @override
  Future<void> loadRequest(LoadRequestParams params) async =>
      loaded.add(params.uri);

  @override
  Future<bool> canGoBack() async => history.length > 1;

  @override
  Future<void> goBack() async {
    goBacks++;
    history.removeLast();
    final url = history.last;
    delegate?.onUrlChange?.call(UrlChange(url: url));
    delegate?.onPageFinished?.call(url);
  }

  @override
  Future<void> reload() async => reloads++;

  @override
  Future<void> clearCache() async => cacheClears++;

  @override
  Future<void> clearLocalStorage() async => storageClears++;
}

class _FakeWebViewWidget extends PlatformWebViewWidget {
  _FakeWebViewWidget(super.params) : super.implementation();

  @override
  Widget build(BuildContext context) =>
      const SizedBox.expand(key: Key('fake-web-view'));
}

class _FakeCookieManager extends PlatformWebViewCookieManager {
  _FakeCookieManager(super.params, this.platform) : super.implementation();

  final FakeWebViewPlatform platform;

  @override
  Future<bool> clearCookies() async {
    platform.cookieClears++;
    return true;
  }
}
