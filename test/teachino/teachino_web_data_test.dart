import 'package:dr/teachino/teachino_web_data.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../support/fake_web_view.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // The platform cannot be unset, so the steps run in order in one test.
  test('wipes cookies, cache and storage only once a web view was used',
      () async {
    final web = FakeWebViewPlatform();
    WebViewPlatform.instance = web;
    expect(teachinoInAppSupported, isTrue);

    // Signing out before any visit starts no web view.
    await clearTeachinoWebData();
    expect(web.controllers, isEmpty);
    expect(web.cookieClears, 0);

    // A visit wipes through its own web view.
    markTeachinoWebViewUsed();
    final controller = WebViewController();
    await clearTeachinoWebData(controller: controller);
    expect(web.cookieClears, 1);
    expect(web.controller.cacheClears, 1);
    expect(web.controller.storageClears, 1);

    // Signing out after a visit wipes through a short-lived one.
    await clearTeachinoWebData();
    expect(web.controllers, hasLength(2));
    expect(web.cookieClears, 2);
    expect(web.controller.cacheClears, 1);
    expect(web.controller.storageClears, 1);
  });
}
