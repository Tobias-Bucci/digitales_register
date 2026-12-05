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

// The requests of the Teachino integration, as the web client makes them.
//
// Redirects are never followed: the tokens are read from their Location
// header, and a token is only ever sent to Teachino's own hosts. The errors
// carry the step and the HTTP status only, never an address, a header or a
// body, since all of them may hold tokens or codes.

import 'package:dio/dio.dart';
import 'package:dr/teachino/teachino_models.dart';
import 'package:dr/teachino/teachino_parsing.dart';

/// A step of the sign-in or a query, for errors.
enum TeachinoStep {
  launch,
  registerCode,
  courses,
  courseSwitch,
  loginToken,
  studentCode,
  course,
  folders,
  calendar,
}

/// Something went wrong with Teachino. [toString] names only the kind, the
/// step and the status.
sealed class TeachinoException implements Exception {
  const TeachinoException(this.step);

  final TeachinoStep? step;
}

/// The register page has no Teachino link: the school does not use it.
final class TeachinoNotAvailableException extends TeachinoException {
  const TeachinoNotAvailableException() : super(null);

  @override
  String toString() => 'TeachinoNotAvailableException';
}

/// No answer: no connection, a timeout or a broken connection.
final class TeachinoNetworkException extends TeachinoException {
  const TeachinoNetworkException(super.step, {this.isTimeout = false});

  final bool isTimeout;

  @override
  String toString() =>
      'TeachinoNetworkException(${step?.name}, timeout: $isTimeout)';
}

/// The register did not hand out a code: its request failed, offline
/// included, or its session could not be renewed.
final class TeachinoRegisterException extends TeachinoException {
  const TeachinoRegisterException() : super(TeachinoStep.registerCode);

  @override
  String toString() => 'TeachinoRegisterException';
}

/// Teachino refused a token, code or session (HTTP 401 or 403, or a GraphQL
/// error that says so).
final class TeachinoAuthException extends TeachinoException {
  const TeachinoAuthException(super.step, {this.statusCode});

  final int? statusCode;

  @override
  String toString() => 'TeachinoAuthException(${step?.name}, $statusCode)';
}

/// An answer the integration does not know: another status, a redirect
/// without the expected Location, another host, or a body it cannot read.
final class TeachinoUnexpectedResponseException extends TeachinoException {
  const TeachinoUnexpectedResponseException(super.step, {this.statusCode});

  final int? statusCode;

  @override
  String toString() =>
      'TeachinoUnexpectedResponseException(${step?.name}, $statusCode)';
}

/// Asks the register (step 2, `api/auth/oauth_generate_code`) for a code for
/// [login], in the session of the account. Returns the decoded answer, or
/// null when the request failed.
typedef TeachinoRegisterCodeRequest = Future<Object?> Function(
  TeachinoRegisterLogin login,
);

const _graphQlHeaders = <String, String>{
  // What the web client sends; Teachino may check them.
  'Origin': 'https://$teachinoAppHost',
  'Referer': 'https://$teachinoAppHost/',
};

const _courseQuery = r'''
query Course($params: PublicSessionInput!) { publicCourse(accessCodeInput: $params) { id name studentAiRestricted shortName backgroundColor foregroundColor __typename } publicCourseFeatures(accessCodeInput: $params) { key __typename } }''';

const _foldersQuery = r'''
query CourseFolders($params: PublicIdInput!) { publicCourseFolders(publicCourseIdInput: $params) { id folder { id name usage __typename } courseId materialCount courseMaterials { id courseId courseVisibility studentEditableUntil courseVisibleAt dates material { id name icon position contentStatistics { fileCount imageCount linkCount noteCount interactiveAssignmentCount __typename } __typename } __typename } __typename } }''';

const _calendarQuery = r'''
query PublicCalendarDaysQuery($params: PublicCalendarDaysInput!) { publicCourseCalendarDays(publicCalendarDaysInput: $params) { id day periodCourse { id name shortName __typename } calendarEvents { ... on CalendarNote { id note __typename } ... on ItemInstance { id item { id icon name contentStatistics { imageCount fileCount interactiveAssignmentCount linkCount noteCount __typename } __typename } __typename } __typename } __typename } }''';

/// The GraphQL error codes that mean the session is not (or no longer)
/// accepted. Other errors are not taken as a reason to sign in again.
const _authErrorCodes = {'UNAUTHENTICATED', 'FORBIDDEN', 'UNAUTHORIZED'};

String _day(DateTime date) => '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';

/// The requests to Teachino, and step 2 through the register.
class TeachinoApi {
  TeachinoApi({
    required Dio dio,
    required this.registerBase,
    required this.requestRegisterCode,
  }) : _dio = dio;

  /// A Dio for Teachino alone: no cookies, no interceptors that record
  /// addresses or bodies.
  static Dio createDio() => Dio(BaseOptions(
        connectTimeout: const Duration(seconds: 15),
        sendTimeout: const Duration(seconds: 15),
        receiveTimeout: const Duration(seconds: 20),
        followRedirects: false,
        maxRedirects: 0,
        // Every status is read by the step that asked.
        validateStatus: (_) => true,
      ));

  final Dio _dio;

  /// Ends every request and frees the connections.
  void close() => _dio.close(force: true);

  /// `{base}/v2/` of the register of the account, to check step 1.
  final Uri registerBase;
  final TeachinoRegisterCodeRequest requestRegisterCode;

  Options get _noRedirects => Options(
        followRedirects: false,
        maxRedirects: 0,
        validateStatus: (_) => true,
        responseType: ResponseType.plain,
      );

  Options get _json => Options(
        followRedirects: false,
        maxRedirects: 0,
        validateStatus: (_) => true,
        contentType: Headers.jsonContentType,
        responseType: ResponseType.json,
        headers: _graphQlHeaders,
      );

  Future<Response<T>> _send<T>(
    TeachinoStep step,
    Future<Response<T>> Function() request,
  ) async {
    try {
      return await request();
    } on DioException catch (error) {
      // Its message and request options hold the address with the token.
      throw TeachinoNetworkException(
        step,
        isTimeout: error.type == DioExceptionType.connectionTimeout ||
            error.type == DioExceptionType.sendTimeout ||
            error.type == DioExceptionType.receiveTimeout,
      );
    }
  }

  /// The absolute Location of a redirect answer, or null.
  Uri? _redirect(Uri requested, Response<Object?> response) {
    final status = response.statusCode ?? 0;
    if (status < 300 || status >= 400) return null;
    return resolveLocation(requested, response.headers.value('location'));
  }

  Never _unexpected(TeachinoStep step, Response<Object?> response) {
    final status = response.statusCode;
    if (status == 401 || status == 403) {
      throw TeachinoAuthException(step, statusCode: status);
    }
    throw TeachinoUnexpectedResponseException(step, statusCode: status);
  }

  /// Steps 1 to 3: from the [launchUrl] of the register page to the courses
  /// of the student and their token.
  Future<TeachinoLaunch> launch(Uri launchUrl, {required DateTime now}) async {
    if (!isTeachinoUri(launchUrl, teachinoApiHost)) {
      throw const TeachinoNotAvailableException();
    }
    final login = await resolveLaunchLink(launchUrl);
    final codeUrl = await generateCode(login);
    return openCodeRedirect(codeUrl, now: now);
  }

  /// Step 1: where the launch link sends the user to sign in at the register.
  Future<TeachinoRegisterLogin> resolveLaunchLink(Uri launchUrl) async {
    const step = TeachinoStep.launch;
    final response = await _send(
        step, () => _dio.getUri<Object?>(launchUrl, options: _noRedirects));
    final location = _redirect(launchUrl, response);
    final login = location == null
        ? null
        : parseRegisterLoginRedirect(location, registerBase: registerBase);
    return login ?? _unexpected(step, response);
  }

  /// Step 2: the register hands out a code for Teachino.
  Future<Uri> generateCode(TeachinoRegisterLogin login) async {
    // The request of the register reports its own failures as null.
    final answer = await requestRegisterCode(login);
    if (answer == null) throw const TeachinoRegisterException();
    return parseOAuthCodeResponse(answer) ??
        (throw const TeachinoUnexpectedResponseException(
            TeachinoStep.registerCode));
  }

  /// Step 3: the code becomes the token and the list of courses.
  Future<TeachinoLaunch> openCodeRedirect(
    Uri codeUrl, {
    required DateTime now,
  }) async {
    const step = TeachinoStep.courses;
    if (!isTeachinoUri(codeUrl, teachinoApiHost)) {
      throw const TeachinoUnexpectedResponseException(step);
    }
    final response = await _send(
        step, () => _dio.getUri<Object?>(codeUrl, options: _noRedirects));
    final location = _redirect(codeUrl, response);
    final launch =
        location == null ? null : parseCoursesRedirect(location, now: now);
    return launch ?? _unexpected(step, response);
  }

  /// Step 4: a short-lived login token for [course].
  Future<TeachinoCourseSwitch> switchCourse(
    TeachinoLaunch launch,
    TeachinoCourseRef course,
  ) async {
    const step = TeachinoStep.courseSwitch;
    final uri = teachinoSwitchUri(launch, course);
    final response = await _send(
        step, () => _dio.getUri<Object?>(uri, options: _noRedirects));
    final location = _redirect(uri, response);
    final result = location == null ? null : parseSwitchRedirect(location);
    return result ?? _unexpected(step, response);
  }

  Future<TeachinoStudentSession> _studentLogin(
    TeachinoStep step,
    String path,
    Map<String, String> body,
  ) async {
    final uri = Uri.https(teachinoApiHost, path);
    final response = await _send(
        step, () => _dio.postUri<Object?>(uri, data: body, options: _json));
    final status = response.statusCode ?? 0;
    if (status == 400 || status == 401 || status == 403 || status == 404) {
      // A token or code Teachino does not (or no longer) accept.
      throw TeachinoAuthException(step, statusCode: status);
    }
    if (status < 200 || status >= 300) _unexpected(step, response);
    return TeachinoStudentSession.fromJson(response.data) ??
        (throw TeachinoUnexpectedResponseException(step, statusCode: status));
  }

  /// Step 5: signs in to the course with the login token of step 4.
  Future<TeachinoStudentSession> loginWithToken(String loginToken) =>
      _studentLogin(TeachinoStep.loginToken, '/course-student/login-token',
          {'token': loginToken});

  /// Signs in to a course again with the student code of an earlier step 5.
  Future<TeachinoStudentSession> loginWithStudentCode(String studentCode) =>
      _studentLogin(TeachinoStep.studentCode, '/course-student/login',
          {'code': studentCode});

  /// Runs a GraphQL [query] and returns its `data`.
  Future<Map<dynamic, dynamic>> _query(
    TeachinoStep step, {
    required String operationName,
    required String query,
    required Map<String, Object?> params,
  }) async {
    final uri = Uri.https(teachinoApiHost, '/graphql');
    final response = await _send(
      step,
      () => _dio.postUri<Object?>(
        uri,
        data: <String, Object?>{
          'operationName': operationName,
          'query': query,
          'variables': {'params': params},
        },
        options: _json,
      ),
    );
    final status = response.statusCode ?? 0;
    if (status < 200 || status >= 300) _unexpected(step, response);
    final body = response.data;
    if (body is! Map) {
      throw TeachinoUnexpectedResponseException(step, statusCode: status);
    }
    final errors = body['errors'];
    if (errors is List && errors.isNotEmpty) {
      final codes = {
        for (final error in errors)
          if (error is Map && error['extensions'] is Map)
            (error['extensions'] as Map)['code']?.toString().toUpperCase(),
      };
      if (codes.any(_authErrorCodes.contains)) {
        throw TeachinoAuthException(step, statusCode: status);
      }
    }
    final data = body['data'];
    if (data is! Map) {
      throw TeachinoUnexpectedResponseException(step, statusCode: status);
    }
    return data;
  }

  Map<String, Object?> _session(TeachinoStudentSession session) => {
        'code': session.courseAccessCode,
        'sessionId': session.sessionId,
      };

  /// Query `Course`. A session that finds no course is taken as refused.
  Future<TeachinoCourse> fetchCourse(TeachinoStudentSession session) async {
    const step = TeachinoStep.course;
    final data = await _query(
      step,
      operationName: 'Course',
      query: _courseQuery,
      params: _session(session),
    );
    return TeachinoCourse.fromQueryData(data) ??
        (throw const TeachinoAuthException(step));
  }

  /// Query `CourseFolders`.
  Future<List<TeachinoFolder>> fetchFolders(
    TeachinoStudentSession session,
  ) async {
    final data = await _query(
      TeachinoStep.folders,
      operationName: 'CourseFolders',
      query: _foldersQuery,
      params: {..._session(session), 'id': session.courseId},
    );
    return TeachinoFolder.listFromQueryData(data);
  }

  /// Query `PublicCalendarDaysQuery` for the days [from] to [to].
  Future<List<TeachinoCalendarDay>> fetchCalendarDays(
    TeachinoStudentSession session, {
    required DateTime from,
    required DateTime to,
  }) async {
    final data = await _query(
      TeachinoStep.calendar,
      operationName: 'PublicCalendarDaysQuery',
      query: _calendarQuery,
      params: {..._session(session), 'fromDay': _day(from), 'toDay': _day(to)},
    );
    return TeachinoCalendarDay.listFromQueryData(data);
  }
}
