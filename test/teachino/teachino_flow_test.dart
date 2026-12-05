import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:dr/teachino/teachino_api.dart';
import 'package:dr/teachino/teachino_models.dart';
import 'package:dr/teachino/teachino_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_teachino.dart';

const _registerBase = 'https://testschool.digitalesregister.it/v2/';

void main() {
  late DateTime now;
  late FakeTeachinoServer server;
  late TeachinoMemorySecretStore secrets;
  late List<TeachinoRegisterLogin> codeRequests;
  late Object? Function(TeachinoRegisterLogin) registerAnswer;
  String? launchUrl;

  String tokenValidFor(Duration duration) =>
      fakeToken(expiresAtMs: now.add(duration).millisecondsSinceEpoch);

  TeachinoRepository repository() {
    final dio = TeachinoApi.createDio()..httpClientAdapter = server;
    return TeachinoRepository(
      api: TeachinoApi(
        dio: dio,
        registerBase: Uri.parse(_registerBase),
        requestRegisterCode: (login) async {
          codeRequests.add(login);
          return registerAnswer(login);
        },
      ),
      secrets: secrets,
      launchUrl: () => launchUrl,
      clock: () => now,
    );
  }

  setUp(() {
    now = DateTime.utc(2026, 12, 5, 10);
    server = FakeTeachinoServer(
      registerBase: _registerBase,
      token: fakeToken(
          expiresAtMs:
              now.add(const Duration(hours: 12)).millisecondsSinceEpoch),
    );
    secrets = TeachinoMemorySecretStore();
    codeRequests = [];
    registerAnswer = (_) => jsonDecode(fakeOAuthCodeBody);
    launchUrl = fakeLaunchUrl;
  });

  group('the courses', () {
    test('come from steps 1 to 3, without following redirects', () async {
      final courses = await repository().loadCourses();

      expect(courses.map((c) => c.name), ['3. Gymnasium M', 'Latein']);
      expect(server.paths, ['/digreg/main', '/digreg/main']);
      expect(server.requests.first.uri.toString(), fakeLaunchUrl);
      expect(server.requests[1].uri.queryParameters['code'], fakeCode);
      for (final request in server.requests) {
        expect(request.options.followRedirects, isFalse);
      }
      // Step 2 asked the register for the client and address of step 1.
      expect(codeRequests.single.clientId, fakeClientId);
      expect(codeRequests.single.redirectUrl,
          'https://api.app.teachino.io/digreg/main?digreg_tenantid=$fakeTenant');
      // No cookie and no register address went to Teachino.
      for (final request in server.requests) {
        expect(request.options.headers.keys.map((k) => k.toLowerCase()),
            isNot(contains('cookie')));
      }
    });

    test('are kept in memory while the token is valid', () async {
      final teachino = repository();
      await teachino.loadCourses();
      await teachino.loadCourses();
      expect(codeRequests, hasLength(1));

      now = now.add(const Duration(hours: 13));
      await teachino.loadCourses();
      expect(codeRequests, hasLength(2));

      await teachino.loadCourses(refresh: true);
      expect(codeRequests, hasLength(3));
    });

    test('two pages asking at once share one sign-in', () async {
      final teachino = repository();
      await Future.wait([teachino.loadCourses(), teachino.loadCourses()]);
      expect(codeRequests, hasLength(1));
    });

    test('without the link Teachino is not available', () async {
      launchUrl = null;
      await expectLater(repository().loadCourses(),
          throwsA(isA<TeachinoNotAvailableException>()));
      expect(server.requests, isEmpty);
    });

    test('a failed register request is an error of the register', () async {
      registerAnswer = (_) => null;
      await expectLater(repository().loadCourses(),
          throwsA(isA<TeachinoRegisterException>()));
    });

    test('a redirect without Location is unexpected and goes no further',
        () async {
      server.overrides['/digreg/main'] = ResponseBody.fromString('', 302);
      await expectLater(
        repository().loadCourses(),
        throwsA(isA<TeachinoUnexpectedResponseException>()
            .having((e) => e.step, 'step', TeachinoStep.launch)),
      );
      expect(codeRequests, isEmpty);
    });

    test('a login page on another host is refused before step 2', () async {
      server.overrides['/digreg/main'] = FakeTeachinoServer.redirect(
          fakeRegisterLoginLocation('https://evil.example/v2/'));
      await expectLater(repository().loadCourses(),
          throwsA(isA<TeachinoUnexpectedResponseException>()));
      expect(codeRequests, isEmpty);
    });

    test('a code for another host is never opened', () async {
      registerAnswer = (_) => {
            'redirect_url': 'https://evil.example/digreg/main?code=$fakeCode',
          };
      await expectLater(repository().loadCourses(),
          throwsA(isA<TeachinoUnexpectedResponseException>()));
      expect(server.count('/digreg/main'), 1);
    });

    test('a network error names neither address nor token', () async {
      server.overrides['/digreg/main'] = DioException.connectionError(
        requestOptions: RequestOptions(path: fakeLaunchUrl),
        reason: 'offline $fakeLaunchUrl',
      );
      Object? error;
      try {
        await repository().loadCourses();
      } catch (e) {
        error = e;
      }
      expect(error, isA<TeachinoNetworkException>());
      expect(error.toString(), isNot(contains('teachino.io')));
      expect(error.toString(), isNot(contains(fakeTenant)));
    });
  });

  group('a course', () {
    const course = TeachinoCourseRef(
      name: '3. Gymnasium M',
      teacherName: 'Teacher One',
      classId: '775',
      subjectId: '6',
      schoolyear: '2026/2027',
    );

    List<Map<dynamic, dynamic>> graphQlBodies() => [
          for (final request in server.requests)
            if (request.uri.path == '/graphql') request.data! as Map,
        ];

    test('signs in with steps 4 and 5 and runs the three queries', () async {
      final teachino = repository();
      final content = await teachino.loadCourseContent(course);

      expect(content.course.name, '3. Gymnasium M');
      expect(content.course.backgroundColor, 0xFF1E88E5);
      expect(content.isEmpty, isTrue);
      expect(teachino.knownCourse(course)?.shortName, 'M');

      final switchRequest = server.requests
          .singleWhere((r) => r.uri.path == '/digreg/student/switch');
      expect(switchRequest.options.followRedirects, isFalse);
      expect(switchRequest.uri.query, contains('schoolyear=2026%2F2027'));
      expect(
          switchRequest.uri.queryParameters, containsPair('class_id', '775'));
      expect(
          switchRequest.uri.queryParameters, containsPair('subject_id', '6'));
      expect(switchRequest.uri.queryParameters,
          containsPair('tenant_id', fakeTenant));
      expect(switchRequest.uri.queryParameters,
          containsPair('school', fakeTenant));

      final login = server.requests
          .singleWhere((r) => r.uri.path == '/course-student/login-token');
      expect(login.data, {'token': fakeLoginToken});

      final bodies = graphQlBodies();
      expect(bodies.map((b) => b['operationName']).toSet(),
          {'Course', 'CourseFolders', 'PublicCalendarDaysQuery'});
      for (final body in bodies) {
        final params = (body['variables'] as Map)['params'] as Map;
        expect(params['code'], fakeAccessCode);
        expect(params['sessionId'], fakeSessionId);
      }
      final folders =
          bodies.singleWhere((b) => b['operationName'] == 'CourseFolders');
      expect(
          ((folders['variables'] as Map)['params'] as Map)['id'], fakeCourseId);
      final calendar = bodies
          .singleWhere((b) => b['operationName'] == 'PublicCalendarDaysQuery');
      final params = (calendar['variables'] as Map)['params'] as Map;
      expect(params['fromDay'], '2026-11-05');
      expect(params['toDay'], '2027-05-06');
      for (final request
          in server.requests.where((r) => r.uri.path == '/graphql')) {
        expect(request.options.headers['Authorization'], isNull);
        expect(request.options.headers['Origin'], 'https://app.teachino.io');
        expect(request.options.contentType, startsWith('application/json'));
      }

      // The student code is kept for the next time.
      expect(secrets.codes, {course.key: fakeStudentCode});
    });

    test('opens again from memory without any sign-in', () async {
      final teachino = repository();
      await teachino.loadCourseContent(course);
      final before = server.requests.length;
      await teachino.loadCourseContent(course);
      expect(server.paths.skip(before), everyElement('/graphql'));
    });

    test('a saved student code spares the register', () async {
      secrets.codes[course.key] = fakeStudentCode;
      await repository().loadCourseContent(course);

      expect(codeRequests, isEmpty);
      expect(server.count('/digreg/student/switch'), 0);
      final login = server.requests
          .singleWhere((r) => r.uri.path == '/course-student/login');
      expect(login.data, {'code': fakeStudentCode});
      final params =
          (graphQlBodies().first['variables'] as Map)['params'] as Map;
      expect(params['sessionId'], '$fakeSessionId-code');
    });

    test('a refused student code is forgotten and replaced', () async {
      secrets.codes[course.key] = 'ZZZZZ-ZZZZZ';
      await repository().loadCourseContent(course);

      expect(codeRequests, hasLength(1));
      expect(secrets.codes, {course.key: fakeStudentCode});
    });

    test('a refused session signs in again once', () async {
      final teachino = repository();
      await teachino.loadCourseContent(course);
      server.refuseGraphQl = 1;

      await teachino.loadCourseContent(course);
      expect(server.count('/digreg/student/switch'), 2);
    });

    test('a session refused twice is an error', () async {
      server.refuseGraphQl = 6;
      await expectLater(repository().loadCourseContent(course),
          throwsA(isA<TeachinoAuthException>()));
      expect(server.count('/digreg/student/switch'), 2);
    });

    test('an expired token signs in through the register again', () async {
      final teachino = repository();
      await teachino.loadCourses();
      now = now.add(const Duration(hours: 13));
      server.token = tokenValidFor(const Duration(hours: 12));

      await teachino.loadCourseContent(course);
      expect(codeRequests, hasLength(2));
    });

    test('a token refused early is renewed once', () async {
      final teachino = repository();
      await teachino.loadCourses();
      // Teachino ended the token before its time.
      server.token = fakeToken(
          expiresAtMs:
              now.add(const Duration(hours: 12)).millisecondsSinceEpoch,
          signature: 'bmV3');

      await teachino.loadCourseContent(course);
      expect(codeRequests, hasLength(2));
      expect(server.count('/digreg/student/switch'), 2);
    });

    test('a switch without the expected redirect is unexpected', () async {
      server.overrides['/digreg/student/switch'] =
          FakeTeachinoServer.redirect('https://app.teachino.io/somewhere');
      await expectLater(
        repository().loadCourseContent(course),
        throwsA(isA<TeachinoUnexpectedResponseException>()
            .having((e) => e.step, 'step', TeachinoStep.courseSwitch)),
      );
    });

    test('a GraphQL error that is not about the session is unexpected',
        () async {
      server.overrides['/graphql'] = () => FakeTeachinoServer.json({
            'errors': [
              {
                'message': 'boom',
                'extensions': {'code': 'INTERNAL_SERVER_ERROR'},
              },
            ],
          });
      await expectLater(repository().loadCourseContent(course),
          throwsA(isA<TeachinoUnexpectedResponseException>()));
    });

    test('an UNAUTHENTICATED GraphQL error signs in again', () async {
      final teachino = repository();
      await teachino.loadCourseContent(course);
      server.overrides['/graphql'] = () => FakeTeachinoServer.json({
            'errors': [
              {
                'message': 'x',
                'extensions': {'code': 'UNAUTHENTICATED'}
              },
            ],
            'data': null,
          });
      await expectLater(teachino.loadCourseContent(course),
          throwsA(isA<TeachinoAuthException>()));
      expect(server.count('/digreg/student/switch'), 2);
    });

    test('content with notes, items and materials is read', () async {
      server.graphQl['CourseFolders'] = {
        'publicCourseFolders': [
          {
            'id': 'f',
            'folder': {'name': 'Unit 1'},
            'materialCount': 1,
            'courseMaterials': [
              {
                'id': 'cm',
                'material': {'name': 'Fractions', 'position': 0}
              },
            ],
          },
        ],
      };
      server.graphQl['PublicCalendarDaysQuery'] = {
        'publicCourseCalendarDays': [
          {
            'id': 'd',
            'day': '2026-12-07',
            'calendarEvents': [
              {'id': 'n', 'note': 'Test', '__typename': 'CalendarNote'},
            ],
          },
        ],
      };
      final content = await repository().loadCourseContent(course);
      expect(content.isEmpty, isFalse);
      expect(content.foldersWithMaterials.single.materials.single.name,
          'Fractions');
      expect(content.calendarDays.single.day, DateTime.utc(2026, 12, 7));
    });

    test('clear forgets tokens and sessions', () async {
      final teachino = repository();
      await teachino.loadCourseContent(course);
      teachino.clear();
      expect(teachino.knownCourse(course), isNull);
      secrets.codes.clear();
      await teachino.loadCourseContent(course);
      expect(codeRequests, hasLength(2));
    });
  });
}
