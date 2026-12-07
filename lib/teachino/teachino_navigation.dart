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

// Where the embedded Teachino website may go. The web view only shows
// Teachino's own pages; everything else leaves the app or is refused. The
// rules are pure so they can be tested without a web view.

import 'package:dr/teachino/teachino_parsing.dart';

/// Teachino's own domain. Its web app, API and files live on subdomains.
const teachinoDomain = 'teachino.io';

/// What the web view does with a navigation of its main frame.
enum TeachinoNavigation {
  /// A page of Teachino: shown in the web view.
  inApp,

  /// A file of Teachino, such as a PDF. The Android web view can neither show
  /// nor save it, so there it goes to the system; WebKit shows it.
  file,

  /// The register's login page: Teachino's session ended and it sends the
  /// user back through the register. The app signs in again instead, since
  /// the web view has no session of the register.
  reauthenticate,

  /// Another website, a mail or phone link: opened by the system.
  external,

  /// Anything else (`javascript:`, `file:`, `intent:`, `data:` and so on):
  /// refused.
  blocked,
}

/// Whether [uri] is an HTTPS page of Teachino: [teachinoDomain] or one of its
/// subdomains, on the default port and without user info.
bool isTeachinoWebUri(Uri uri) {
  if (uri.scheme != 'https' || uri.userInfo.isNotEmpty) return false;
  if (uri.hasPort && uri.port != 443) return false;
  final host = uri.host.toLowerCase();
  return host == teachinoDomain || host.endsWith('.$teachinoDomain');
}

/// The endings of files a web view cannot be relied on to show.
const _fileExtensions = {
  'pdf',
  'doc',
  'docx',
  'xls',
  'xlsx',
  'ppt',
  'pptx',
  'odt',
  'ods',
  'odp',
  'rtf',
  'csv',
  'txt',
  'zip',
  'rar',
  '7z',
  'mp3',
  'wav',
  'm4a',
  'mp4',
  'mov',
  'ggb',
};

bool _looksLikeFile(Uri uri) {
  final segments = uri.pathSegments;
  if (segments.isEmpty) return false;
  final last = segments.last.toLowerCase();
  final dot = last.lastIndexOf('.');
  if (dot < 0 || dot == last.length - 1) return false;
  return _fileExtensions.contains(last.substring(dot + 1));
}

/// What to do with a navigation of the main frame to [uri], [registerBase]
/// being `{base}/v2/` of the account's register.
TeachinoNavigation classifyTeachinoNavigation(
  Uri uri, {
  required Uri registerBase,
}) {
  switch (uri.scheme.toLowerCase()) {
    case 'about':
      // about:blank and about:srcdoc hold no content of their own.
      return uri.path == 'blank' || uri.path == 'srcdoc'
          ? TeachinoNavigation.inApp
          : TeachinoNavigation.blocked;
    case 'mailto' || 'tel':
      return TeachinoNavigation.external;
    case 'https':
      if (isTeachinoWebUri(uri)) {
        return _looksLikeFile(uri)
            ? TeachinoNavigation.file
            : TeachinoNavigation.inApp;
      }
      if (parseRegisterLoginRedirect(uri, registerBase: registerBase) != null) {
        return TeachinoNavigation.reauthenticate;
      }
      return uri.host.isEmpty || uri.userInfo.isNotEmpty
          ? TeachinoNavigation.blocked
          : TeachinoNavigation.external;
    case 'http':
      // A register reached over HTTP, as a local test server is.
      if (parseRegisterLoginRedirect(uri, registerBase: registerBase) != null) {
        return TeachinoNavigation.reauthenticate;
      }
      return uri.host.isEmpty || uri.userInfo.isNotEmpty
          ? TeachinoNavigation.blocked
          : TeachinoNavigation.external;
    default:
      return TeachinoNavigation.blocked;
  }
}
