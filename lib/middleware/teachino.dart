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

// Teachino: its data belongs to the session it was loaded in. Step 2 of the
// sign-in goes out on the register session of the account; the rest talks to
// Teachino with a Dio of its own, without the register's cookies.

/// Whether this build can talk to Teachino. The browser cannot: Teachino's
/// hosts send no CORS headers for the app, and the school proxy only serves
/// the register hosts.
bool get teachinoSupported => !kIsWeb;

/// Replaces the Dio that talks to Teachino, in tests.
@visibleForTesting
dio.Dio Function()? teachinoDioOverride;

/// Replaces where the student codes are kept, in tests.
@visibleForTesting
TeachinoSecretStore Function(AccountScope scope)? teachinoSecretStoreOverride;

/// Replaces the clock of the repository, in tests.
@visibleForTesting
DateTime Function()? teachinoClockOverride;

/// The namespace of the student codes in the secure storage.
const teachinoStudentCodesNamespace = 'teachinoStudentCodes';

/// The key of the student codes of [scope]: names neither user nor school.
String teachinoStudentCodesKey(AccountScope scope) =>
    accountCacheKey(teachinoStudentCodesNamespace, scope);

_TeachinoBinding? _teachino;

/// The repository of the session the app is in, recreated when it changes.
class _TeachinoBinding {
  _TeachinoBinding(this.session) {
    final wrapper = session.wrapper;
    repository = TeachinoRepository(
      api: TeachinoApi(
        dio: teachinoDioOverride?.call() ?? TeachinoApi.createDio(),
        registerBase: Uri.parse(wrapper.baseAddress),
        requestRegisterCode: (login) => session.send(
          'api/auth/oauth_generate_code',
          args: <String, Object?>{
            'clientId': login.clientId,
            'redirect_url': login.redirectUrl,
          },
        ),
      ),
      secrets: teachinoSecretStoreOverride?.call(session.scope) ??
          _SecureTeachinoSecretStore(session.scope),
      launchUrl: () => launchUrl,
      clock: teachinoClockOverride,
    );
  }

  final _Session session;
  late final TeachinoRepository repository;
  String? launchUrl;

  void dispose() {
    repository.clear();
    repository.api.close();
  }

  bool isFor(_Session other) =>
      session.isCurrent &&
      session.generation == other.generation &&
      identical(session.wrapper, other.wrapper) &&
      session.scope == other.scope;
}

/// The Teachino data of the account the app is in now, with the link of its
/// register page. Whatever it returns after the app left the account ends in
/// [StaleSessionException].
TeachinoDataSource teachinoDataSource({required String? launchUrl}) {
  final session = _Session.capture();
  var binding = _teachino;
  if (binding == null || !binding.isFor(session)) {
    binding?.dispose();
    binding = _teachino = _TeachinoBinding(session);
  }
  binding.launchUrl = launchUrl;
  return _SessionTeachinoDataSource(binding);
}

/// Forgets the Teachino tokens and sessions in memory, for tests.
@visibleForTesting
void resetTeachinoForTest() {
  _teachino?.dispose();
  _teachino = null;
}

class _SessionTeachinoDataSource implements TeachinoDataSource {
  _SessionTeachinoDataSource(this._binding);

  final _TeachinoBinding _binding;

  _Session get _session => _binding.session;

  Future<T> _inSession<T>(Future<T> Function() load) async {
    _session.ensureCurrent();
    try {
      final result = await load();
      _session.ensureCurrent();
      return result;
    } catch (_) {
      // A session the app has left stays silent.
      _session.ensureCurrent();
      rethrow;
    }
  }

  @override
  Future<List<TeachinoCourseRef>> loadCourses({bool refresh = false}) =>
      _inSession(() => _binding.repository.loadCourses(refresh: refresh));

  @override
  TeachinoCourse? knownCourse(TeachinoCourseRef course) =>
      _session.isCurrent ? _binding.repository.knownCourse(course) : null;

  @override
  Future<TeachinoCourseContent> loadCourseContent(TeachinoCourseRef course) =>
      _inSession(() => _binding.repository.loadCourseContent(course));
}

/// The student codes of an account in the secure storage, as one JSON map
/// from course to code. Like the page caches they are not written while
/// saving of data is off; without them the app signs in through the register.
class _SecureTeachinoSecretStore implements TeachinoSecretStore {
  _SecureTeachinoSecretStore(this.scope);

  final AccountScope scope;

  /// Read, change and write of the map one at a time.
  static final _lock = Mutex();

  String get _key => teachinoStudentCodesKey(scope);

  Future<Map<String, String>> _load() async {
    final raw = await secureStorage.read(key: _key);
    if (raw == null) return {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return {};
      return {
        for (final entry in decoded.entries)
          if (entry.key is String && entry.value is String)
            entry.key as String: entry.value as String,
      };
    } on FormatException {
      privacyLog('technical_operation');
      return {};
    }
  }

  @override
  Future<String?> readStudentCode(String courseKey) async =>
      (await _load())[courseKey];

  @override
  Future<void> writeStudentCode(String courseKey, String code) =>
      _lock.protect(() async {
        if (!localDataPolicy.mayStoreCaches) return;
        final codes = await _load();
        if (codes[courseKey] == code) return;
        codes[courseKey] = code;
        await secureStorage.write(key: _key, value: jsonEncode(codes));
      });

  @override
  Future<void> deleteStudentCode(String courseKey) => _lock.protect(() async {
        final codes = await _load();
        if (codes.remove(courseKey) == null) return;
        if (codes.isEmpty) {
          await secureStorage.delete(key: _key);
        } else {
          await secureStorage.write(key: _key, value: jsonEncode(codes));
        }
      });
}
