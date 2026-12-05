import 'dart:convert';

import 'package:dio/dio.dart';

// Fake values only: no real tenant, client id, code or token.
const fakeTenant = 'testschool';
const fakeClientId = 'FAKECLIENTID0001';
const fakeCode = 'FAKE-OAUTH-CODE';
const fakeLoginToken = 'FAKE-LOGIN-TOKEN';
const fakeStudentCode = 'AAAAA-BBBBB';
const fakeAccessCode = 'acc0de';
const fakeCourseId = 'course-1';
const fakeSessionId = 'session-1';

const fakeLaunchUrl = 'https://api.app.teachino.io/digreg/main'
    '?tenant_id=$fakeTenant&school=Test+School+Name';

/// A token as Teachino builds it: base64url(JSON payload) + "." + signature.
String fakeToken(
    {required int expiresAtMs, String signature = 'c2lnbmF0dXJl'}) {
  final payload = base64Url
      .encode(utf8.encode(jsonEncode({
        'integrationExternalId': 'x',
        'tenantUserId': 'u',
        'expiresAt': expiresAtMs,
      })))
      .replaceAll('=', '');
  return '$payload.$signature';
}

const fakeCourses = [
  {
    'name': '3. Gymnasium M',
    'teacherName': 'Teacher One',
    'classId': '775',
    'subjectId': '6',
    'schoolyear': '2026/2027',
  },
  {
    'name': 'Latein',
    'teacherName': 'Teacher Two',
    'classId': 775,
    'subjectId': 9,
    'schoolyear': '2026/2027',
  },
];

/// The Location of step 1, as the server writes it (with "&&").
String fakeRegisterLoginLocation(String registerBase) =>
    '${registerBase}login?client_id=$fakeClientId&&redirect_url='
    '${Uri.encodeComponent('https://api.app.teachino.io/digreg/main?digreg_tenantid=$fakeTenant')}';

/// The JSON of step 2, with escaped slashes as PHP writes them.
const fakeOAuthCodeBody = '{"redirect_url":"https:\\/\\/api.app.teachino.io'
    '\\/digreg\\/main?digreg_tenantid=$fakeTenant&code=$fakeCode'
    '&school_id=$fakeTenant"}';

class RecordedRequest {
  RecordedRequest(this.method, this.uri, this.data, this.options);

  final String method;
  final Uri uri;
  final Object? data;
  final RequestOptions options;
}

/// Answers like Teachino's hosts, as seen in the traffic of the web client.
class FakeTeachinoServer implements HttpClientAdapter {
  FakeTeachinoServer({required this.registerBase, required this.token});

  final String registerBase;
  String token;
  final requests = <RecordedRequest>[];

  /// Overrides by path: a status, an exception to throw, a ResponseBody for
  /// one request, or a function that makes one for every request.
  final overrides = <String, Object>{};

  /// GraphQL answers by operation name; the defaults are empty lists.
  final graphQl = <String, Object?>{};

  /// How many more GraphQL requests answer 401.
  int refuseGraphQl = 0;

  /// The student codes Teachino accepts.
  final acceptedStudentCodes = <String>{fakeStudentCode};

  Iterable<String> get paths => requests.map((r) => r.uri.path);

  int count(String path) => paths.where((p) => p == path).length;

  static ResponseBody redirect(String location) =>
      ResponseBody.fromString('', 302, headers: {
        'location': [location],
      });

  static ResponseBody json(Object? body, {int status = 200}) =>
      ResponseBody.fromString(jsonEncode(body), status, headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      });

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<List<int>>? requestStream, Future<void>? cancelFuture) async {
    final uri = options.uri;
    requests.add(RecordedRequest(options.method, uri, options.data, options));
    final override = overrides[uri.path];
    if (override is ResponseBody Function()) return override();
    if (override is ResponseBody) return override;
    if (override is int) return ResponseBody.fromString('', override);
    if (override is Exception) throw override;
    switch (uri.path) {
      case '/digreg/main' when uri.queryParameters.containsKey('code'):
        final courses = Uri.encodeQueryComponent(jsonEncode(fakeCourses));
        return redirect('https://app.teachino.io/embed/student/courses/'
            '?source=digreg&tenant_id=$fakeTenant&school=$fakeTenant'
            '&courses=$courses&token=$token');
      case '/digreg/main':
        return redirect(fakeRegisterLoginLocation(registerBase));
      case '/digreg/student/switch':
        if (uri.queryParameters['token'] != token) {
          return ResponseBody.fromString('', 401);
        }
        return redirect('https://app.teachino.io/c/$fakeAccessCode/'
            '?&altCodes=$fakeAccessCode&altCourseIds=$fakeCourseId'
            '&loginToken=$fakeLoginToken');
      case '/course-student/login-token':
        if ((options.data as Map)['token'] != fakeLoginToken) {
          return json({'message': 'invalid'}, status: 401);
        }
        return json({
          'sessionId': fakeSessionId,
          'courseId': fakeCourseId,
          'courseName': '3. Gymnasium M',
          'name': 'Student',
          'courseAccessCode': fakeAccessCode,
          'studentCode': fakeStudentCode,
        });
      case '/course-student/login':
        if (!acceptedStudentCodes.contains((options.data as Map)['code'])) {
          return json({'message': 'invalid'}, status: 401);
        }
        return json({
          'sessionId': '$fakeSessionId-code',
          'courseId': fakeCourseId,
          'courseName': '3. Gymnasium M',
          'name': 'Student',
          'courseAccessCode': fakeAccessCode,
        });
      case '/graphql':
        if (refuseGraphQl > 0) {
          refuseGraphQl--;
          return ResponseBody.fromString('', 401);
        }
        final body = options.data as Map;
        final operation = body['operationName'] as String;
        return json({
          'data': graphQl[operation] ??
              switch (operation) {
                'Course' => {
                    'publicCourse': {
                      'id': fakeCourseId,
                      'name': '3. Gymnasium M',
                      'shortName': 'M',
                      'studentAiRestricted': false,
                      'backgroundColor': '#1e88e5',
                      'foregroundColor': '#ffffff',
                      '__typename': 'PublicCourse',
                    },
                    'publicCourseFeatures': [
                      {'key': 'todos', '__typename': 'CourseFeature'},
                    ],
                  },
                'CourseFolders' => {'publicCourseFolders': <Object?>[]},
                _ => {'publicCourseCalendarDays': <Object?>[]},
              },
        });
    }
    return ResponseBody.fromString('', 404);
  }

  @override
  void close({bool force = false}) {}
}
