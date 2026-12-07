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

// What the in-app web view of Teachino keeps: its cookies, cache and web
// storage hold the Teachino session of one account. They are wiped before
// every visit, after it, and when the app signs out or switches account, so
// no session reaches another account. The app has no other web view, so
// wiping all of the web view's data touches nothing else.

import 'package:flutter/foundation.dart';
import 'package:webview_flutter/webview_flutter.dart';

/// Whether this platform can show Teachino inside the app. The web view
/// plugin has implementations for Android, iOS and macOS only; on Windows,
/// Linux and the web there is none, and Teachino opens in the browser.
bool get teachinoInAppSupported => !kIsWeb && WebViewPlatform.instance != null;

/// Whether a Teachino web view was opened since the app started, so that
/// signing out does not start a web view only to find it empty.
bool _usedThisRun = false;

/// Notes that a Teachino web view is being created.
void markTeachinoWebViewUsed() => _usedThisRun = true;

/// Replaces [clearTeachinoWebData], in tests.
@visibleForTesting
Future<void> Function({WebViewController? controller})?
    teachinoWebDataClearOverride;

/// Wipes the cookies, cache and web storage of the web view. [controller] is
/// the web view about to load or just closed; without one, a short-lived
/// controller does the wiping, but only if a web view was used in this run
/// (an earlier run's data is wiped before the next visit loads anything).
///
/// Every part is attempted; a failure is reported to the caller after all of
/// them were tried, so it can decide whether to go on.
Future<void> clearTeachinoWebData({WebViewController? controller}) async {
  final override = teachinoWebDataClearOverride;
  if (override != null) return override(controller: controller);
  if (!teachinoInAppSupported) return;
  if (controller == null && !_usedThisRun) return;
  final target = controller ?? WebViewController();
  Object? failure;
  StackTrace? failureStack;
  Future<void> attempt(Future<void> Function() operation) async {
    try {
      await operation();
    } catch (error, stack) {
      failure ??= error;
      failureStack ??= stack;
    }
  }

  await attempt(() async {
    await WebViewCookieManager().clearCookies();
  });
  await attempt(target.clearCache);
  await attempt(target.clearLocalStorage);
  if (failure case final error?) {
    Error.throwWithStackTrace(error, failureStack!);
  }
}
