import 'dart:convert';

import 'package:dr/teachino/teachino_models.dart';
import 'package:dr/teachino/teachino_parsing.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_teachino.dart';

final _registerBase = Uri.parse('https://testschool.digitalesregister.it/v2/');
final _now = DateTime.utc(2026, 12, 5, 10);

void main() {
  group('the Teachino link of the register page', () {
    String sidebar(String href) => '''
<ul class="sidebar">
  <li><a href="/v2/#student/dashboard">Dashboard</a></li>
  <li><a href="$href" target="_blank"><img src="teachino.svg" alt="Teachino"> Teachino</a></li>
</ul>''';

    test('is found with any tenant and school name', () {
      expect(findTeachinoLaunchUrl(sidebar(fakeLaunchUrl)), fakeLaunchUrl);
      const other = 'https://api.app.teachino.io/digreg/main'
          '?tenant_id=another-school&school=Another+School';
      expect(findTeachinoLaunchUrl(sidebar(other)), other);
    });

    test('decodes &amp; in the attribute', () {
      final html = sidebar(fakeLaunchUrl.replaceAll('&', '&amp;'));
      expect(findTeachinoLaunchUrl(html), fakeLaunchUrl);
    });

    test('accepts single quotes', () {
      expect(
        findTeachinoLaunchUrl("<a target=_blank href='$fakeLaunchUrl'>T</a>"),
        fakeLaunchUrl,
      );
    });

    test('is absent when the school does not use Teachino', () {
      expect(findTeachinoLaunchUrl(sidebar('/v2/#student/grades')), isNull);
      expect(findTeachinoLaunchUrl(''), isNull);
    });

    test('ignores other hosts, plain http and links without a tenant', () {
      for (final href in [
        'https://api.app.teachino.io.evil.example/digreg/main?tenant_id=x',
        'http://api.app.teachino.io/digreg/main?tenant_id=x',
        'https://api.app.teachino.io/other?tenant_id=x',
        'https://api.app.teachino.io/digreg/main?school=x',
      ]) {
        expect(findTeachinoLaunchUrl(sidebar(href)), isNull, reason: href);
      }
    });
  });

  group('loose query parsing', () {
    test('skips the empty parts of "&&" and "?&"', () {
      expect(parseLooseQuery('a=1&&b=2&'), {'a': '1', 'b': '2'});
      expect(parseLooseQuery('&a=1'), {'a': '1'});
    });

    test('keeps + in raw values and reads it as space elsewhere', () {
      expect(
        parseLooseQuery('t=a+b&s=a+b', rawPlus: {'t'}),
        {'t': 'a+b', 's': 'a b'},
      );
    });

    test('rejects malformed escapes', () {
      expect(parseLooseQuery('a=%zz'), isNull);
      expect(parseLooseQuery('a=%'), isNull);
    });
  });

  group('step 1: the redirect to the register login', () {
    Uri location(String value) =>
        resolveLocation(Uri.parse(fakeLaunchUrl), value)!;

    test('gives client_id and redirect_url despite "&&"', () {
      final login = parseRegisterLoginRedirect(
        location(fakeRegisterLoginLocation(_registerBase.toString())),
        registerBase: _registerBase,
      )!;
      expect(login.clientId, fakeClientId);
      expect(login.redirectUrl,
          'https://api.app.teachino.io/digreg/main?digreg_tenantid=$fakeTenant');
    });

    test('also in another order and with a single "&"', () {
      final login = parseRegisterLoginRedirect(
        location('https://testschool.digitalesregister.it/v2/login'
            '?redirect_url=${Uri.encodeComponent('https://api.app.teachino.io/x')}'
            '&client_id=abc'),
        registerBase: _registerBase,
      )!;
      expect(login.clientId, 'abc');
      expect(login.redirectUrl, 'https://api.app.teachino.io/x');
    });

    test('refuses another host than the register', () {
      expect(
        parseRegisterLoginRedirect(
          location(fakeRegisterLoginLocation(
              'https://other.digitalesregister.it/v2/')),
          registerBase: _registerBase,
        ),
        isNull,
      );
    });

    test('refuses a return address that is not Teachino', () {
      expect(
        parseRegisterLoginRedirect(
          location('https://testschool.digitalesregister.it/v2/login'
              '?client_id=abc&&redirect_url=${Uri.encodeComponent('https://evil.example/x')}'),
          registerBase: _registerBase,
        ),
        isNull,
      );
    });

    test('refuses a redirect without client_id', () {
      expect(
        parseRegisterLoginRedirect(
          location('https://testschool.digitalesregister.it/v2/login'
              '?redirect_url=${Uri.encodeComponent('https://api.app.teachino.io/x')}'),
          registerBase: _registerBase,
        ),
        isNull,
      );
    });

    test('resolves a relative Location', () {
      final resolved = resolveLocation(
          Uri.parse('https://testschool.digitalesregister.it/v2/x'),
          'login?client_id=a');
      expect(resolved.toString(),
          'https://testschool.digitalesregister.it/v2/login?client_id=a');
      expect(resolveLocation(Uri.parse(fakeLaunchUrl), null), isNull);
      expect(resolveLocation(Uri.parse(fakeLaunchUrl), '  '), isNull);
    });
  });

  group('step 2: the code of the register', () {
    test('reads JSON with escaped slashes', () {
      final uri = parseOAuthCodeResponse(fakeOAuthCodeBody)!;
      expect(uri.host, 'api.app.teachino.io');
      expect(uri.queryParameters['code'], fakeCode);
      expect(parseOAuthCodeResponse(jsonDecode(fakeOAuthCodeBody)), uri);
    });

    test('refuses other hosts, missing codes and other shapes', () {
      for (final body in [
        {'redirect_url': 'https://evil.example/digreg/main?code=x'},
        {'redirect_url': 'https://api.app.teachino.io/digreg/main?a=1'},
        {'error': 'no'},
        'not json',
        null,
        <Object?>[],
      ]) {
        expect(parseOAuthCodeResponse(body), isNull, reason: '$body');
      }
    });
  });

  group('step 3: courses and token', () {
    final token = fakeToken(
        expiresAtMs:
            _now.add(const Duration(hours: 12)).millisecondsSinceEpoch);

    Uri coursesLocation({Object? courses = fakeCourses, String? withToken}) {
      final encoded = courses == null
          ? ''
          : '&courses=${Uri.encodeQueryComponent(jsonEncode(courses))}';
      return Uri.parse('https://app.teachino.io/embed/student/courses/'
          '?source=digreg&tenant_id=$fakeTenant&school=$fakeTenant$encoded'
          '&token=${withToken ?? token}');
    }

    test('reads courses, token, tenant and expiry', () {
      final launch = parseCoursesRedirect(coursesLocation(), now: _now)!;
      expect(launch.token, token);
      expect(launch.tenantId, fakeTenant);
      expect(launch.school, fakeTenant);
      expect(launch.expiresAt, _now.add(const Duration(hours: 12)));
      expect(launch.courses.map((c) => c.key),
          ['775|6|2026/2027', '775|9|2026/2027']);
      expect(launch.courses.first.name, '3. Gymnasium M');
      expect(launch.courses.first.teacherName, 'Teacher One');
      expect(launch.toString(), isNot(contains(token)));
    });

    test('skips courses without ids and duplicates', () {
      final launch = parseCoursesRedirect(
        coursesLocation(courses: [
          ...fakeCourses,
          fakeCourses.first,
          {'name': 'No ids'},
          'not a course',
        ]),
        now: _now,
      )!;
      expect(launch.courses, hasLength(2));
    });

    test('without courses is an empty list', () {
      expect(
          parseCoursesRedirect(coursesLocation(courses: null), now: _now)!
              .courses,
          isEmpty);
    });

    test('an opaque token expires after the fallback lifetime', () {
      final launch = parseCoursesRedirect(
          coursesLocation(withToken: 'opaque-token'),
          now: _now)!;
      expect(launch.expiresAt, _now.add(const Duration(minutes: 30)));
    });

    test('refuses other hosts, missing tokens and broken JSON', () {
      expect(
          parseCoursesRedirect(
              Uri.parse('https://evil.example/embed/?token=$token'),
              now: _now),
          isNull);
      expect(
          parseCoursesRedirect(
              Uri.parse('https://app.teachino.io/embed/?courses=%5B'),
              now: _now),
          isNull);
      expect(
          parseCoursesRedirect(
                  Uri.parse(
                      'https://app.teachino.io/embed/?courses=%5B%5D&token=a'),
                  now: _now)!
              .courses,
          isEmpty);
      expect(
          parseCoursesRedirect(
              Uri.parse('https://app.teachino.io/embed/?courses=x&token=a'),
              now: _now),
          isNull);
    });

    test('reads the expiry only from a well-formed token', () {
      expect(teachinoTokenExpiry(token), _now.add(const Duration(hours: 12)));
      expect(teachinoTokenExpiry('a.b.c'), isNull);
      expect(teachinoTokenExpiry('!!!.sig'), isNull);
      expect(
          teachinoTokenExpiry(
              '${base64Url.encode(utf8.encode('{"expiresAt":"soon"}'))}.s'),
          isNull);
    });
  });

  group('step 4: the switch to a course', () {
    test('gives access code and login token', () {
      final result = parseSwitchRedirect(Uri.parse(
          'https://app.teachino.io/c/$fakeAccessCode/?&altCodes=$fakeAccessCode'
          '&altCourseIds=$fakeCourseId&loginToken=$fakeLoginToken'))!;
      expect(result.accessCode, fakeAccessCode);
      expect(result.loginToken, fakeLoginToken);
      expect(result.toString(), isNot(contains(fakeLoginToken)));
    });

    test('refuses other hosts, paths and missing tokens', () {
      for (final location in [
        'https://evil.example/c/a/?loginToken=t',
        'https://app.teachino.io/d/a/?loginToken=t',
        'https://app.teachino.io/c/a/?altCodes=a',
        'https://app.teachino.io/c//?loginToken=t',
      ]) {
        expect(parseSwitchRedirect(Uri.parse(location)), isNull,
            reason: location);
      }
    });

    test('its address encodes the school year', () {
      final launch = TeachinoLaunch(
        token: 'tok',
        tenantId: fakeTenant,
        school: fakeTenant,
        courses: const [],
        expiresAt: _now,
      );
      const course = TeachinoCourseRef(
        name: 'n',
        teacherName: 't',
        classId: '775',
        subjectId: '6',
        schoolyear: '2026/2027',
      );
      final uri = teachinoSwitchUri(launch, course);
      expect(
          uri.toString(),
          'https://api.app.teachino.io/digreg/student/switch?tenant_id=testschool'
          '&school=testschool&class_id=775&subject_id=6'
          '&schoolyear=2026%2F2027&token=tok');
    });
  });

  group('GraphQL answers', () {
    test('a course with colors and features', () {
      final course = TeachinoCourse.fromQueryData({
        'publicCourse': {
          'id': 'c',
          'name': 'Math',
          'shortName': 'M',
          'backgroundColor': '#1e88e5',
          'foregroundColor': '#fff',
          'studentAiRestricted': true,
        },
        'publicCourseFeatures': [
          {'key': 'todos'},
          {'key': 'archive'},
          {'nothing': 1},
        ],
      })!;
      expect(course.backgroundColor, 0xFF1E88E5);
      expect(course.foregroundColor, 0xFFFFFFFF);
      expect(course.studentAiRestricted, isTrue);
      expect(course.features, {'todos', 'archive'});
      expect(TeachinoCourse.fromQueryData({'publicCourse': null}), isNull);
    });

    test('colors Teachino might send', () {
      expect(parseTeachinoColor('#11223380'), 0x80112233);
      expect(parseTeachinoColor('rgb(1,2,3)'), isNull);
      expect(parseTeachinoColor('#12345'), isNull);
      expect(parseTeachinoColor(null), isNull);
    });

    test('folders sort their materials and tolerate missing fields', () {
      final folders = TeachinoFolder.listFromQueryData({
        'publicCourseFolders': [
          {
            'id': 'f1',
            'folder': {'id': 'x', 'name': 'Unit 1', 'usage': 'default'},
            'materialCount': 3,
            'courseMaterials': [
              {
                'id': 'm2',
                'material': {'name': 'Second', 'position': 2},
              },
              {
                'id': 'm1',
                'material': {
                  'name': 'First',
                  'position': 1,
                  'contentStatistics': {'fileCount': 2, 'linkCount': 1},
                },
              },
              {
                'id': 'm3',
                'material': {'name': 'Unplaced'}
              },
              {'id': 'broken'},
            ],
          },
          {'id': 'f2'},
          'garbage',
        ],
      });
      expect(folders, hasLength(2));
      expect(folders.first.name, 'Unit 1');
      expect(folders.first.materials.map((m) => m.name),
          ['First', 'Second', 'Unplaced']);
      expect(folders.first.materials.first.statistics.fileCount, 2);
      expect(folders[1].materials, isEmpty);
      expect(TeachinoFolder.listFromQueryData(null), isEmpty);
    });

    test('calendar days keep the ones with events, in order', () {
      final days = TeachinoCalendarDay.listFromQueryData({
        'publicCourseCalendarDays': [
          {
            'id': 'd2',
            'day': '2026-12-10',
            'periodCourse': {'name': 'Math', 'shortName': ''},
            'calendarEvents': [
              {
                'id': 'n',
                'note': 'Bring a ruler',
                '__typename': 'CalendarNote'
              },
              {
                'id': 'i',
                '__typename': 'ItemInstance',
                'item': {'name': 'Worksheet', 'contentStatistics': {}},
              },
              {'id': 'q', '__typename': 'SomethingNew'},
            ],
          },
          {
            'id': 'd1',
            'day': '2026-12-01',
            'calendarEvents': [
              {'id': 'n', 'note': 'Early', '__typename': 'CalendarNote'},
            ]
          },
          {'id': 'empty', 'day': '2026-12-02', 'calendarEvents': []},
          {
            'id': 'bad',
            'day': '2026-02-31',
            'calendarEvents': [{}]
          },
        ],
      });
      expect(days.map((d) => d.id), ['d1', 'd2']);
      final events = days[1].events;
      expect(days[1].periodName, 'Math');
      expect(events[0], isA<TeachinoCalendarNote>());
      expect((events[0] as TeachinoCalendarNote).note, 'Bring a ruler');
      expect(events[1], isA<TeachinoCalendarItem>());
      expect(events[2], isA<TeachinoUnknownEvent>());
    });

    test('student sessions need session, course and access code', () {
      final session = TeachinoStudentSession.fromJson({
        'sessionId': 's',
        'courseId': 'c',
        'courseName': 'n',
        'name': 'x',
        'courseAccessCode': 'a',
        'studentCode': fakeStudentCode,
      })!;
      expect(session.studentCode, fakeStudentCode);
      expect(session.toString(), isNot(contains(fakeStudentCode)));
      expect(TeachinoStudentSession.fromJson({'sessionId': 's'}), isNull);
      expect(TeachinoStudentSession.fromJson('x'), isNull);
    });
  });
}
