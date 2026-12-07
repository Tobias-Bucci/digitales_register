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

part of 'middleware.dart';

// Teachino: the app signs the student in and the Teachino website does the
// rest, in the in-app web view or the browser. Step 2 of the sign-in goes out
// on the register session of the account; step 1 talks to Teachino with a
// Dio of its own, without the register's cookies.

/// Whether this build can sign in to Teachino. The browser cannot: Teachino's
/// hosts send no CORS headers for the app, and the school proxy only serves
/// the register hosts.
bool get teachinoSupported => !kIsWeb;

/// Replaces the Dio that talks to Teachino, in tests.
@visibleForTesting
dio.Dio Function()? teachinoDioOverride;

/// The namespace of the student codes the native Teachino pages kept in the
/// secure storage (until December 2026). Nothing writes it any more; it is
/// only deleted.
const teachinoStudentCodesNamespace = 'teachinoStudentCodes';

/// The key of the student codes of [scope]: names neither user nor school.
String teachinoStudentCodesKey(AccountScope scope) =>
    accountCacheKey(teachinoStudentCodesNamespace, scope);

/// The register base of the account the app is in now (`{base}/v2/`), which
/// the web view needs to recognise the register's login page.
Uri teachinoRegisterBase() => Uri.parse(_Session.capture().wrapper.baseAddress);

/// The one-time address that signs the student of the account the app is in
/// now in to Teachino, from the [launchUrl] of its register page.
///
/// Fails with a [TeachinoException], or with [StaleSessionException] once the
/// app has left the account. The address holds a one-time code: never log
/// or show it.
Future<Uri> teachinoSignInUrl({required String launchUrl}) async {
  final session = _Session.capture();
  session.ensureCurrent();
  // The codes of the native pages are of no use any more.
  unawaited(_deleteObsoleteTeachinoCodes(session.scope));
  final api = TeachinoApi(
    dio: teachinoDioOverride?.call() ?? TeachinoApi.createDio(),
    registerBase: Uri.parse(session.wrapper.baseAddress),
    requestRegisterCode: (login) => session.send(
      'api/auth/oauth_generate_code',
      args: <String, Object?>{
        'clientId': login.clientId,
        'redirect_url': login.redirectUrl,
      },
    ),
  );
  try {
    final uri = Uri.tryParse(launchUrl);
    if (uri == null) throw const TeachinoNotAvailableException();
    final result = await api.signInUrl(uri);
    session.ensureCurrent();
    return result;
  } catch (_) {
    // A session the app has left stays silent.
    session.ensureCurrent();
    rethrow;
  } finally {
    api.close();
  }
}

Future<void> _deleteObsoleteTeachinoCodes(AccountScope scope) async {
  try {
    await secureStorage.delete(key: teachinoStudentCodesKey(scope));
  } catch (error, stack) {
    diagnostics.report(error, stack, DiagnosticError.storage);
  }
}

/// Wipes the Teachino session of the web view, when the app signs out or
/// switches account. Never fails: the next visit wipes it before it loads.
Future<void> _clearTeachinoWebSession() async {
  try {
    await clearTeachinoWebData();
  } catch (error, stack) {
    diagnostics.report(error, stack, DiagnosticError.storage);
  }
}
