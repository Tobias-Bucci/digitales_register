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

import 'package:dr/host_platform.dart';
import 'package:dr/main.dart' show showSnackBar, tr;
import 'package:dr/platform_adapter.dart';
import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';

const _maxLinkLength = 2048;

final _foreignScheme = RegExp(r'^[a-zA-Z][a-zA-Z0-9+.-]*:(?!\d)');
final _whitespace = RegExp(r'\s');

/// Where a link typed by a teacher leads, or null if it is not one the app
/// should open: only web addresses count. A missing scheme, as in
/// `www.example.org`, means https.
Uri? parseExternalLink(String? value) {
  final text = value?.trim();
  if (text == null ||
      text.isEmpty ||
      text.length > _maxLinkLength ||
      text.contains(_whitespace)) {
    return null;
  }
  final hasScheme = text.contains('://');
  if (!hasScheme && _foreignScheme.hasMatch(text)) return null;
  final uri = Uri.tryParse(hasScheme ? text : 'https://$text');
  if (uri == null || (uri.scheme != 'https' && uri.scheme != 'http')) {
    return null;
  }
  // `https://school.it@example.org` only looks like it leads to the school.
  if (uri.userInfo.isNotEmpty) return null;
  return uri.host.contains('.') ? uri : null;
}

/// What to show below a link called [name]: where it leads, or the link as it
/// was typed if it is not a valid one. Null if [name] already says as much.
String? linkCaption(String name, String? link) {
  final text = link?.trim();
  if (text == null || text.isEmpty || text == name.trim()) return null;
  return parseExternalLink(text)?.host ?? text;
}

/// A piece of a text: a link if [uri] is set, plain text otherwise.
@immutable
class TextLinkSegment {
  const TextLinkSegment(this.text, [this.uri]);

  final String text;
  final Uri? uri;

  @override
  bool operator ==(Object other) =>
      other is TextLinkSegment && other.text == text && other.uri == uri;

  @override
  int get hashCode => Object.hash(text, uri);

  @override
  String toString() => 'TextLinkSegment($text, $uri)';
}

// Quotes end an address, typographic ones too: „…“, «…» (#143).
final _linkInText = RegExp(
  r'''(?<![\w@./-])(?:https?://|www\.)[^\s<>"'“”„«»‹›]+''',
  caseSensitive: false,
);

const _sentencePunctuation = '.,;:!?';
const _closingBrackets = {')': '(', ']': '[', '}': '{'};

/// Sentence punctuation after a link, and a closing bracket that was opened
/// before it, belong to the text around it.
String _withoutTrailingText(String match) {
  var end = match.length;
  while (end > 0) {
    final last = match[end - 1];
    final opening = _closingBrackets[last];
    final unbalanced = opening != null &&
        opening.allMatches(match.substring(0, end)).length <
            last.allMatches(match.substring(0, end)).length;
    if (!_sentencePunctuation.contains(last) && !unbalanced) break;
    end--;
  }
  return match.substring(0, end);
}

/// Splits [text] around the web addresses in it. What looks like an address
/// but is not a valid one stays plain text.
List<TextLinkSegment> splitTextLinks(String text) {
  final segments = <TextLinkSegment>[];
  var position = 0;
  for (final match in _linkInText.allMatches(text)) {
    final link = _withoutTrailingText(match.group(0)!);
    final uri = parseExternalLink(link);
    if (uri == null) continue;
    if (match.start > position) {
      segments.add(TextLinkSegment(text.substring(position, match.start)));
    }
    segments.add(TextLinkSegment(link, uri));
    position = match.start + link.length;
  }
  if (position < text.length) {
    segments.add(TextLinkSegment(text.substring(position)));
  }
  return segments;
}

/// Replaces the system browser and the mail app in tests.
@visibleForTesting
Future<bool> Function(Uri uri)? externalLinkLauncherOverride;

/// The window of the web app that a web address opens in: a new tab, so the
/// app stays open. The other platforms ignore it.
const _newTab = '_blank';

/// Opens [uri] in the app the system chooses for it. False if none could.
/// Only for addresses this file has checked or built itself.
Future<bool> _launch(Uri uri, {String? webWindowName}) async {
  try {
    final launcher = externalLinkLauncherOverride;
    return launcher != null
        ? await launcher(uri)
        : await launchUrl(
            uri,
            mode: LaunchMode.externalApplication,
            webOnlyWindowName: webWindowName,
          );
  } catch (_) {
    return false;
  }
}

/// Opens [uri] in the app the system chooses for it: the browser, the mail
/// or phone app. Only for a web, mail or phone address its caller has
/// checked. False if none could open it; the caller tells the user.
Future<bool> launchCheckedUri(Uri uri) => _launch(uri, webWindowName: _newTab);

/// Opens [link] in the system browser, if [parseExternalLink] accepts it.
/// False if it is not a web address or the browser could not open it; the
/// caller tells the user.
Future<bool> launchExternalLink(String? link) async {
  final uri = parseExternalLink(link);
  if (uri == null) return false;
  return _launch(uri, webWindowName: _newTab);
}

/// Opens [link] in the system browser and tells the user if that fails.
Future<bool> openExternalLink(String? link) async {
  final opened = await launchExternalLink(link);
  if (!opened) _showLinkOpenFailed();
  return opened;
}

/// A plain e-mail address: nothing that would add recipients, a subject or a
/// text to the e-mail.
final _mailAddress =
    RegExp(r'^[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)+$');

/// Starts an e-mail to [address] in the mail app and tells the user if that
/// fails. Only for the app's own fixed addresses: text from outside the app
/// goes through [openExternalLink], which opens web addresses only.
Future<bool> openMailTo(String address) async {
  final opened = _mailAddress.hasMatch(address) &&
      // No window name: the web app leaves the choice to the browser, which
      // opens a mail link in the same tab where it must (Safari).
      await _launch(Uri(scheme: 'mailto', path: address));
  if (!opened) _showLinkOpenFailed();
  return opened;
}

/// The package of the app on Google Play.
const playStorePackageId = 'it.bucci.digitalesregister';

/// The page of the app in Apple's App Store (iPhone and iPad).
const appStoreUrl =
    'https://apps.apple.com/us/app/digitales-register-s%C3%BCdtirol/id6823350366';

/// The product of the app in the Microsoft Store.
const microsoftStoreProductId = '9N6033B6640C';

/// The page of the app on the Microsoft Store website.
const microsoftStoreUrl =
    'https://apps.microsoft.com/detail/$microsoftStoreProductId';

/// The page of the app on Flathub.
const flathubUrl =
    'https://flathub.org/en/apps/io.github.tobias_bucci.digitales_register';

/// The stores the app is published in, where users can rate it.
enum AppStore { googlePlay, appStore, microsoftStore, flathub }

/// The store that publishes the app for this platform, or null where there
/// is none (the web app). The settings offer to rate the app there.
AppStore? get currentAppStore {
  if (isAndroidPlatform) return AppStore.googlePlay;
  if (HostPlatform.isIOS || HostPlatform.isMacOS) return AppStore.appStore;
  if (HostPlatform.isWindows) return AppStore.microsoftStore;
  if (HostPlatform.isLinux) return AppStore.flathub;
  return null;
}

/// Opens the page of the app in [store] where it can be rated. Tells the user
/// if nothing opens.
Future<bool> openStoreReviews(AppStore store) => switch (store) {
      AppStore.googlePlay => openPlayStoreReviews(playStorePackageId),
      // Apple's link opens the App Store app at the form for a review.
      AppStore.appStore => openExternalLink('$appStoreUrl?action=write-review'),
      AppStore.microsoftStore => _openStoreAppOrWebsite(
          Uri.parse(
            'ms-windows-store://review/?ProductId=$microsoftStoreProductId',
          ),
          microsoftStoreUrl,
        ),
      AppStore.flathub => openExternalLink(flathubUrl),
    };

/// Opens the reviews of the app [packageId] in the Play Store app, or its page
/// on the Play Store website if the Store app is missing or cannot open it.
/// Tells the user if neither opens.
Future<bool> openPlayStoreReviews(String packageId) => _openStoreAppOrWebsite(
      Uri.parse(
        'market://details?id=${Uri.encodeQueryComponent(packageId)}'
        '&showAllReviews=true',
      ),
      Uri.https('play.google.com', '/store/apps/details', {'id': packageId})
          .toString(),
    );

/// Opens [storeApp], an address of a store app, or [website] in the browser if
/// the store app is missing or cannot open it. Tells the user if neither
/// opens.
Future<bool> _openStoreAppOrWebsite(Uri storeApp, String website) async {
  if (await _launch(storeApp)) return true;
  return openExternalLink(website);
}

void _showLinkOpenFailed() => showSnackBar(tr('navigation.linkOpenFailed'));
