import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:dr/account_scope.dart';
import 'package:dr/local_data_inventory.dart';
import 'package:dr/middleware/middleware.dart' as middleware;
import 'package:dr/middleware/middleware.dart';
import 'package:dr/teachino/teachino_api.dart';
import 'package:dr/teachino/teachino_models.dart';
import 'package:dr/wrapper.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/test_harness.dart';
import 'fake_teachino.dart';

class _OnlineWrapper extends Wrapper {
  @override
  Future<bool> refreshNoInternet() async => noInternet = false;
}

String _configPage({bool teachino = true}) => '''
<script>var currentUserId=1;
var config = { auto_logout_seconds: 300, };</script>
<img id="navigationProfilePicture" src="profile.png">Test User<
${teachino ? '<a href="${fakeLaunchUrl.replaceAll('&', '&amp;')}" target="_blank"><img alt="Teachino"></a>' : ''}
''';

/// The register: sign-in, the register page and the code for Teachino.
class _SchoolServer implements HttpClientAdapter {
  bool teachino = true;
  final codeRequests = <RequestOptions>[];
  Object? codeAnswer = fakeOAuthCodeBody;

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<List<int>>? requestStream, Future<void>? cancelFuture) async {
    final path = options.path;
    if (path.endsWith('api/auth/login')) {
      return ResponseBody.fromString(jsonEncode({'loggedIn': true}), 200,
          headers: {
            Headers.contentTypeHeader: ['application/json'],
            'set-cookie': ['session=test; Path=/'],
          });
    }
    if (path.endsWith('/v2/')) {
      return ResponseBody.fromString(_configPage(teachino: teachino), 200,
          headers: {
            Headers.contentTypeHeader: ['text/html'],
          });
    }
    if (path.endsWith('api/auth/oauth_generate_code')) {
      codeRequests.add(options);
      final answer = codeAnswer;
      if (answer is int) return ResponseBody.fromString('', answer);
      // As the server sends it: JSON text with escaped slashes.
      return ResponseBody.fromString(answer! as String, 200, headers: {
        Headers.contentTypeHeader: ['application/json'],
      });
    }
    return ResponseBody.fromString('', 404);
  }

  @override
  void close({bool force = false}) {}
}

const _course = TeachinoCourseRef(
  name: '3. Gymnasium M',
  teacherName: 'Teacher One',
  classId: '775',
  subjectId: '6',
  schoolyear: '2026/2027',
);

void main() {
  late _SchoolServer school;
  late FakeTeachinoServer teachino;
  late Wrapper session;

  Future<void> signIn() async {
    session = _OnlineWrapper()..safeMode = false;
    session.dio.httpClientAdapter = school;
    middleware.wrapper = session;
    addTearDown(() => session.logout(hard: true));
    await session.login('user', 'password', null, testServerUrl,
        logout: () {},
        configLoaded: () => null,
        relogin: () {},
        addProtocolItem: (_) {});
  }

  setUp(() async {
    await bootstrapTestEnvironment();
    school = _SchoolServer();
    teachino = FakeTeachinoServer(
      registerBase: '$testServerUrl/v2/',
      token: fakeToken(
          expiresAtMs: DateTime.now()
              .add(const Duration(hours: 12))
              .millisecondsSinceEpoch),
    );
    teachinoDioOverride =
        () => TeachinoApi.createDio()..httpClientAdapter = teachino;
    await signIn();
  });

  tearDown(() async {
    resetTeachinoForTest();
    teachinoDioOverride = null;
    await resetTestState();
  });

  test('the register page gives the link of the school', () {
    expect(session.config.teachinoLaunchUrl, fakeLaunchUrl);
  });

  test('a school without Teachino has no link', () async {
    school.teachino = false;
    await signIn();
    expect(session.config.teachinoLaunchUrl, isNull);
  });

  test('step 2 goes out on the register session of the account', () async {
    final courses =
        await teachinoDataSource(launchUrl: fakeLaunchUrl).loadCourses();

    expect(courses, hasLength(2));
    final request = school.codeRequests.single;
    expect(request.method, 'POST');
    expect(request.data, {
      'clientId': fakeClientId,
      'redirect_url':
          'https://api.app.teachino.io/digreg/main?digreg_tenantid=$fakeTenant',
    });
    expect(request.headers['cookie'], contains('session=test'));
    // Teachino never sees the register's cookie.
    for (final r in teachino.requests) {
      expect(r.options.headers['cookie'], isNull);
    }
  });

  test('a register that refuses the code is an error of the register',
      () async {
    school.codeAnswer = 500;
    await expectLater(
        teachinoDataSource(launchUrl: fakeLaunchUrl).loadCourses(),
        throwsA(isA<TeachinoRegisterException>()));
  });

  test('the student code goes to the secure storage of the account only',
      () async {
    await teachinoDataSource(launchUrl: fakeLaunchUrl)
        .loadCourseContent(_course);

    final scope = AccountScope(testServerUrl, 'user');
    final key = teachinoStudentCodesKey(scope);
    expect(key, isNot(contains('user')));
    expect(key, isNot(contains('example')));
    final stored = jsonDecode((await secureStorage.read(key: key))!) as Map;
    expect(stored, {_course.key: fakeStudentCode});

    // Deleting the data of the account takes it along.
    await localDataInventory.deleteForAccount(
      LocalDataAccount(scope: scope, storageKey: 'unused'),
      LocalDataTrigger.deleteData,
    );
    expect(await secureStorage.read(key: key), isNull);
  });

  test('no student code is kept while saving of data is off', () async {
    localDataPolicy.noDataSavingReader = () => true;
    addTearDown(localDataPolicy.reset);
    await teachinoDataSource(launchUrl: fakeLaunchUrl)
        .loadCourseContent(_course);
    expect(
        await secureStorage.read(
            key: teachinoStudentCodesKey(AccountScope(testServerUrl, 'user'))),
        isNull);
  });

  test('another session starts over, the old one stays silent', () async {
    final old = teachinoDataSource(launchUrl: fakeLaunchUrl);
    await old.loadCourses();
    await signIn();

    await expectLater(old.loadCourses(), throwsA(isA<StaleSessionException>()));
    expect(old.knownCourse(_course), isNull);
    await teachinoDataSource(launchUrl: fakeLaunchUrl).loadCourses();
    expect(school.codeRequests, hasLength(2));
  });
}
