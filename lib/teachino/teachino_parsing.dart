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

// Parsing of the redirects and answers of the sign-in from the register to
// Teachino. Every function here is pure and returns null for an answer it does
// not recognise, so the callers decide what that means.
//
// Only the hosts and shapes seen in the traffic of the web client are
// accepted: a code or token is never sent to a host that is not Teachino's.

import 'dart:convert';

import 'package:dr/teachino/teachino_models.dart';

/// The host of Teachino's API: the sign-in links and the GraphQL endpoint.
const teachinoApiHost = 'api.app.teachino.io';

/// The host of Teachino's web app, where the redirects with tokens lead.
const teachinoAppHost = 'app.teachino.io';

/// Whether [uri] is an HTTPS address on [host], without user info.
bool isTeachinoUri(Uri uri, String host) =>
    uri.scheme == 'https' &&
    uri.host.toLowerCase() == host &&
    uri.userInfo.isEmpty &&
    (!uri.hasPort || uri.port == 443);

final _launchLinkPattern = RegExp(
  r'''href\s*=\s*(["'])(https://api\.app\.teachino\.io/digreg/main\?[^"'\s<>]*)\1''',
  caseSensitive: false,
);

/// The link of the register's sidebar that opens Teachino, as found in the
/// HTML of the register page (`GET {base}/v2/`). Null when the page has none:
/// Teachino is not enabled for the school.
String? findTeachinoLaunchUrl(String html) {
  for (final match in _launchLinkPattern.allMatches(html)) {
    final raw = _decodeHtmlAttribute(match.group(2)!);
    final uri = Uri.tryParse(raw);
    if (uri == null ||
        !isTeachinoUri(uri, teachinoApiHost) ||
        uri.path != '/digreg/main') {
      continue;
    }
    final tenant = parseLooseQuery(uri.query)?['tenant_id'];
    if (tenant == null || tenant.isEmpty) continue;
    return raw;
  }
  return null;
}

String _decodeHtmlAttribute(String value) => value
    .replaceAll('&amp;', '&')
    .replaceAll('&#38;', '&')
    .replaceAll('&quot;', '"')
    .replaceAll('&#39;', "'");

/// The parameters of a raw (still encoded) [query].
///
/// Unlike [Uri.queryParameters] it skips empty parts, as in `a=1&&b=2` or
/// `?&a=1`, and keeps the first of repeated keys. The values of [rawPlus] keep
/// a `+` instead of reading it as a space: tokens are passed through them.
/// Null when an escape is malformed.
Map<String, String>? parseLooseQuery(
  String query, {
  Set<String> rawPlus = const {},
}) {
  // Uri.decodeComponent throws an error, not an exception, for these.
  if (RegExp('%(?![0-9A-Fa-f]{2})').hasMatch(query)) return null;
  final result = <String, String>{};
  try {
    for (final part in query.split('&')) {
      if (part.isEmpty) continue;
      final separator = part.indexOf('=');
      final rawKey = separator < 0 ? part : part.substring(0, separator);
      final rawValue = separator < 0 ? '' : part.substring(separator + 1);
      final key = Uri.decodeQueryComponent(rawKey);
      if (key.isEmpty) continue;
      result.putIfAbsent(
        key,
        () => rawPlus.contains(key)
            ? Uri.decodeComponent(rawValue)
            : Uri.decodeQueryComponent(rawValue),
      );
    }
  } on FormatException {
    // Escapes that are not UTF-8.
    return null;
  }
  return result;
}

/// [location] of a redirect to the request [requestUri], made absolute.
Uri? resolveLocation(Uri requestUri, String? location) {
  if (location == null || location.trim().isEmpty) return null;
  final parsed = Uri.tryParse(location.trim());
  if (parsed == null) return null;
  try {
    return requestUri.resolveUri(parsed);
  } on FormatException {
    return null;
  }
}

/// Step 1: Teachino's launch link redirects to the register's login page,
/// `{base}/v2/login?client_id=<id>&&redirect_url=<encoded url>`.
///
/// The page must be on the register's own host ([registerBase]) and the
/// address it would return to must be Teachino's API.
TeachinoRegisterLogin? parseRegisterLoginRedirect(
  Uri location, {
  required Uri registerBase,
}) {
  if (location.scheme != registerBase.scheme ||
      location.host.toLowerCase() != registerBase.host.toLowerCase() ||
      location.port != registerBase.port ||
      location.userInfo.isNotEmpty ||
      !location.path.endsWith('/login')) {
    return null;
  }
  final query = parseLooseQuery(location.query);
  final clientId = query?['client_id']?.trim();
  final redirectUrl = query?['redirect_url']?.trim();
  if (clientId == null ||
      clientId.isEmpty ||
      redirectUrl == null ||
      redirectUrl.isEmpty) {
    return null;
  }
  final redirect = Uri.tryParse(redirectUrl);
  if (redirect == null || !isTeachinoUri(redirect, teachinoApiHost)) {
    return null;
  }
  return TeachinoRegisterLogin(clientId: clientId, redirectUrl: redirectUrl);
}

/// Step 2: the answer of `api/auth/oauth_generate_code`,
/// `{"redirect_url": "https://api.app.teachino.io/...&code=<code>..."}`.
///
/// [response] is the decoded JSON or its text (escaped slashes included).
/// The address must be Teachino's API and carry a code.
Uri? parseOAuthCodeResponse(Object? response) {
  var decoded = response;
  if (decoded is String) {
    try {
      decoded = jsonDecode(decoded);
    } on FormatException {
      return null;
    }
  }
  if (decoded is! Map) return null;
  final value = decoded['redirect_url'];
  if (value is! String || value.trim().isEmpty) return null;
  final uri = Uri.tryParse(value.trim());
  if (uri == null || !isTeachinoUri(uri, teachinoApiHost)) return null;
  final code = parseLooseQuery(uri.query)?['code'];
  if (code == null || code.isEmpty) return null;
  return uri;
}

/// Step 3: the address with the code redirects to Teachino's app with the
/// courses of the student and the token that opens them:
/// `https://app.teachino.io/embed/student/courses/?...&courses=<json>&token=<token>`.
///
/// [now] decides the expiry when the token does not tell it.
TeachinoLaunch? parseCoursesRedirect(
  Uri location, {
  required DateTime now,
  Duration fallbackLifetime = const Duration(minutes: 30),
}) {
  if (!isTeachinoUri(location, teachinoAppHost)) return null;
  final query = parseLooseQuery(location.query, rawPlus: const {'token'});
  if (query == null) return null;
  final token = query['token']?.trim();
  if (token == null || token.isEmpty || token.contains(RegExp(r'\s'))) {
    return null;
  }
  final rawCourses = query['courses'];
  final courses = <TeachinoCourseRef>[];
  if (rawCourses != null && rawCourses.trim().isNotEmpty) {
    final Object? decoded;
    try {
      decoded = jsonDecode(rawCourses);
    } on FormatException {
      return null;
    }
    if (decoded is! List) return null;
    final seen = <String>{};
    for (final item in decoded) {
      if (item is! Map) continue;
      final course = TeachinoCourseRef.fromJson(item);
      if (course != null && seen.add(course.key)) courses.add(course);
    }
  }
  final tenant = query['tenant_id']?.trim();
  final school = query['school']?.trim();
  final expiresAt = teachinoTokenExpiry(token);
  return TeachinoLaunch(
    token: token,
    tenantId: tenant == null || tenant.isEmpty ? null : tenant,
    school: school == null || school.isEmpty ? null : school,
    courses: courses,
    expiresAt: expiresAt != null && expiresAt.isAfter(now)
        ? expiresAt
        : now.add(fallbackLifetime),
  );
}

/// When the token of step 3 expires, read from its payload
/// (`<base64url(JSON)>.<signature>`, field `expiresAt` in milliseconds).
///
/// The token is opaque to the app: null whenever it does not have exactly
/// that shape.
DateTime? teachinoTokenExpiry(String token) {
  final parts = token.split('.');
  if (parts.length != 2 || parts[0].isEmpty) return null;
  try {
    final payload =
        utf8.decode(base64Url.decode(base64Url.normalize(parts[0])));
    final decoded = jsonDecode(payload);
    if (decoded is! Map) return null;
    final expiresAt = decoded['expiresAt'];
    // DateTime reaches no further than 8.64e15 milliseconds.
    if (expiresAt is! num ||
        !expiresAt.isFinite ||
        expiresAt <= 0 ||
        expiresAt > 8640000000000000) {
      return null;
    }
    return DateTime.fromMillisecondsSinceEpoch(expiresAt.toInt(), isUtc: true);
  } on FormatException {
    return null;
  }
}

/// Step 4: switching to a course redirects to the course in Teachino's app
/// with a short-lived login token:
/// `https://app.teachino.io/c/<accessCode>/?&altCodes=...&loginToken=<token>`.
TeachinoCourseSwitch? parseSwitchRedirect(Uri location) {
  if (!isTeachinoUri(location, teachinoAppHost)) return null;
  final segments =
      location.pathSegments.where((segment) => segment.isNotEmpty).toList();
  if (segments.length != 2 || segments[0] != 'c' || segments[1].isEmpty) {
    return null;
  }
  final query = parseLooseQuery(location.query, rawPlus: const {'loginToken'});
  final loginToken = query?['loginToken']?.trim();
  if (loginToken == null ||
      loginToken.isEmpty ||
      loginToken.contains(RegExp(r'\s'))) {
    return null;
  }
  return TeachinoCourseSwitch(accessCode: segments[1], loginToken: loginToken);
}

/// The address of step 4 for [course], with the [launch] of step 3.
Uri teachinoSwitchUri(TeachinoLaunch launch, TeachinoCourseRef course) {
  // The web client sends the tenant as both tenant and school.
  final tenant = launch.tenantId ?? launch.school ?? '';
  final school = launch.school ?? tenant;
  final parameters = <String, String>{
    'tenant_id': tenant,
    'school': school,
    'class_id': course.classId,
    'subject_id': course.subjectId,
    'schoolyear': course.schoolyear,
    'token': launch.token,
  };
  return Uri(
    scheme: 'https',
    host: teachinoApiHost,
    path: '/digreg/student/switch',
    query: parameters.entries
        .map((e) =>
            '${Uri.encodeQueryComponent(e.key)}=${Uri.encodeComponent(e.value)}')
        .join('&'),
  );
}

/// A color of Teachino (`#rgb`, `#rrggbb` or `#rrggbbaa`) as ARGB, or null.
int? parseTeachinoColor(Object? value) {
  if (value is! String) return null;
  var hex = value.trim();
  if (!hex.startsWith('#')) return null;
  hex = hex.substring(1);
  if (!RegExp(r'^[0-9a-fA-F]+$').hasMatch(hex)) return null;
  if (hex.length == 3) {
    hex = hex.split('').map((c) => '$c$c').join();
  }
  if (hex.length == 6) return 0xFF000000 | int.parse(hex, radix: 16);
  if (hex.length == 8) {
    final rgb = int.parse(hex.substring(0, 6), radix: 16);
    final alpha = int.parse(hex.substring(6), radix: 16);
    return (alpha << 24) | rgb;
  }
  return null;
}
