import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:dr/account_scope.dart';
import 'package:dr/local_data_inventory.dart';
import 'package:dr/middleware/middleware.dart' as middleware;
import 'package:dr/middleware/middleware.dart';
import 'package:dr/teachino/teachino_api.dart';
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
    teachino = FakeTeachinoServer(registerBase: '$testServerUrl/v2/');
    teachinoDioOverride =
        () => TeachinoApi.createDio()..httpClientAdapter = teachino;
    await signIn();
  });

  tearDown(() async {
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

  test('the sign-in address comes from the register session of the account',
      () async {
    final url = await teachinoSignInUrl(launchUrl: fakeLaunchUrl);

    expect(url, fakeSignInUrl);
    expect(teachinoRegisterBase(), Uri.parse('$testServerUrl/v2/'));
    final request = school.codeRequests.single;
    expect(request.method, 'POST');
    expect(request.data, {
      'clientId': fakeClientId,
      'redirect_url':
          'https://api.app.teachino.io/digreg/main?digreg_tenantid=$fakeTenant',
    });
    expect(request.headers['cookie'], contains('session=test'));
    // Teachino never sees the register's cookie, and the app follows none
    // of its redirects.
    final launch = teachino.requests.single;
    expect(launch.uri, Uri.parse(fakeLaunchUrl));
    expect(launch.headers['cookie'], isNull);
    expect(launch.followRedirects, isFalse);
  });

  test('a register that refuses the code is an error of the register',
      () async {
    school.codeAnswer = 500;
    await expectLater(teachinoSignInUrl(launchUrl: fakeLaunchUrl),
        throwsA(isA<TeachinoRegisterException>()));
  });

  test('a launch link that Teachino refuses is a refused sign-in', () async {
    teachino.status = 403;
    await expectLater(teachinoSignInUrl(launchUrl: fakeLaunchUrl),
        throwsA(isA<TeachinoAuthException>()));
    expect(school.codeRequests, isEmpty);
  });

  test('a link that is not Teachino is never requested', () async {
    await expectLater(
        teachinoSignInUrl(launchUrl: 'https://example.org/digreg/main?x=1'),
        throwsA(isA<TeachinoNotAvailableException>()));
    expect(teachino.requests, isEmpty);
  });

  test('a sign-in the app has left behind stays silent', () async {
    final pending = expectLater(teachinoSignInUrl(launchUrl: fakeLaunchUrl),
        throwsA(isA<StaleSessionException>()));
    await signIn();
    await pending;
  });

  test('the student codes of the native pages are deleted', () async {
    final scope = AccountScope(testServerUrl, 'user');
    final key = teachinoStudentCodesKey(scope);
    expect(key, isNot(contains('user')));
    await secureStorage.write(key: key, value: '{"course":"AAAAA-BBBBB"}');

    await teachinoSignInUrl(launchUrl: fakeLaunchUrl);
    await pumpEventQueue();
    expect(await secureStorage.read(key: key), isNull);

    // Deleting the data of an account still takes them along.
    await secureStorage.write(key: key, value: '{"course":"AAAAA-BBBBB"}');
    await localDataInventory.deleteForAccount(
      LocalDataAccount(scope: scope, storageKey: 'unused'),
      LocalDataTrigger.deleteData,
    );
    expect(await secureStorage.read(key: key), isNull);
  });
}
