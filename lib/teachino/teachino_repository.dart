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

import 'dart:async';

import 'package:dr/teachino/teachino_api.dart';
import 'package:dr/teachino/teachino_models.dart';

/// Where the student code of each course is kept. It is a credential: the
/// implementation of the app keeps it in the secure storage of the account.
abstract interface class TeachinoSecretStore {
  Future<String?> readStudentCode(String courseKey);
  Future<void> writeStudentCode(String courseKey, String code);
  Future<void> deleteStudentCode(String courseKey);
}

/// Keeps nothing, for tests and as a fallback.
class TeachinoMemorySecretStore implements TeachinoSecretStore {
  final codes = <String, String>{};

  @override
  Future<String?> readStudentCode(String courseKey) async => codes[courseKey];

  @override
  Future<void> writeStudentCode(String courseKey, String code) async =>
      codes[courseKey] = code;

  @override
  Future<void> deleteStudentCode(String courseKey) async =>
      codes.remove(courseKey);
}

/// What the Teachino pages read.
abstract interface class TeachinoDataSource {
  /// The courses of the student. [refresh] signs in through the register
  /// again even while the token is valid.
  Future<List<TeachinoCourseRef>> loadCourses({bool refresh = false});

  /// What is known of [course] from an earlier visit, such as its colors.
  TeachinoCourse? knownCourse(TeachinoCourseRef course);

  /// The course, its folders and the days of its calendar with something on
  /// them.
  Future<TeachinoCourseContent> loadCourseContent(TeachinoCourseRef course);
}

/// The Teachino data of one account.
///
/// The token of the register and the sessions of the courses stay in
/// memory; only the student codes go to [secrets]. A refused token or
/// session is renewed once, then the error stands.
class TeachinoRepository implements TeachinoDataSource {
  TeachinoRepository({
    required this.api,
    required this.secrets,
    required this.launchUrl,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final TeachinoApi api;
  final TeachinoSecretStore secrets;

  /// The link of the register page, or null without Teachino.
  final String? Function() launchUrl;
  final DateTime Function() _clock;

  TeachinoLaunch? _launch;
  Future<TeachinoLaunch>? _pendingLaunch;
  final _sessions = <String, TeachinoStudentSession>{};
  final _courses = <String, TeachinoCourse>{};

  /// How far the calendar reaches back and ahead, about six months in all as
  /// in the web client.
  static const calendarPast = Duration(days: 30);
  static const calendarAhead = Duration(days: 152);

  /// Forgets every token and session, for example when the account changes.
  void clear() {
    _launch = null;
    _pendingLaunch = null;
    _sessions.clear();
    _courses.clear();
  }

  Future<TeachinoLaunch> _currentLaunch({bool refresh = false}) {
    final launch = _launch;
    if (!refresh && launch != null && launch.isValidAt(_clock())) {
      return Future.value(launch);
    }
    // Two pages asking at once share one sign-in.
    return _pendingLaunch ??= _signIn().whenComplete(() {
      _pendingLaunch = null;
    });
  }

  Future<TeachinoLaunch> _signIn() async {
    final url = launchUrl();
    final uri = url == null ? null : Uri.tryParse(url);
    if (uri == null) throw const TeachinoNotAvailableException();
    final launch = await api.launch(uri, now: _clock());
    _launch = launch;
    return launch;
  }

  @override
  Future<List<TeachinoCourseRef>> loadCourses({bool refresh = false}) async =>
      (await _currentLaunch(refresh: refresh)).courses;

  @override
  TeachinoCourse? knownCourse(TeachinoCourseRef course) => _courses[course.key];

  @override
  Future<TeachinoCourseContent> loadCourseContent(
    TeachinoCourseRef course,
  ) async {
    var session = await _session(course);
    try {
      return await _fetchContent(course, session);
    } on TeachinoAuthException {
      // The session ended: once more with a new one from the register.
      _sessions.remove(course.key);
      session = await _session(course, throughRegister: true);
      return _fetchContent(course, session);
    }
  }

  Future<TeachinoCourseContent> _fetchContent(
    TeachinoCourseRef ref,
    TeachinoStudentSession session,
  ) async {
    final today = _clock();
    final day = DateTime.utc(today.year, today.month, today.day);
    final results = await Future.wait<Object>([
      api.fetchCourse(session),
      api.fetchFolders(session),
      api.fetchCalendarDays(
        session,
        from: day.subtract(calendarPast),
        to: day.add(calendarAhead),
      ),
    ]);
    final course = results[0] as TeachinoCourse;
    _courses[ref.key] = course;
    return TeachinoCourseContent(
      course: course,
      folders: results[1] as List<TeachinoFolder>,
      calendarDays: results[2] as List<TeachinoCalendarDay>,
    );
  }

  /// A session for [course]: the one in memory, one from the saved student
  /// code, or a new one through the register. [throughRegister] skips the
  /// first two.
  Future<TeachinoStudentSession> _session(
    TeachinoCourseRef course, {
    bool throughRegister = false,
  }) async {
    if (!throughRegister) {
      final known = _sessions[course.key];
      if (known != null) return known;
      final fromCode = await _sessionFromStudentCode(course);
      if (fromCode != null) return _sessions[course.key] = fromCode;
    }
    final session = await _sessionThroughRegister(course);
    _sessions[course.key] = session;
    final code = session.studentCode;
    if (code != null) {
      // Losing the code only costs a sign-in through the register later.
      try {
        await secrets.writeStudentCode(course.key, code);
      } catch (_) {}
    }
    return session;
  }

  Future<TeachinoStudentSession?> _sessionFromStudentCode(
    TeachinoCourseRef course,
  ) async {
    String? code;
    try {
      code = await secrets.readStudentCode(course.key);
    } catch (_) {
      return null;
    }
    if (code == null || code.isEmpty) return null;
    try {
      return await api.loginWithStudentCode(code);
    } on TeachinoAuthException {
      // Teachino no longer takes it; the register gives a new one.
      try {
        await secrets.deleteStudentCode(course.key);
      } catch (_) {}
      return null;
    }
  }

  Future<TeachinoStudentSession> _sessionThroughRegister(
    TeachinoCourseRef course,
  ) async {
    final hadValidLaunch = _launch != null &&
        _launch!.isValidAt(_clock()) &&
        _pendingLaunch == null;
    var launch = await _currentLaunch();
    TeachinoCourseSwitch courseSwitch;
    try {
      courseSwitch = await api.switchCourse(launch, course);
    } on TeachinoException catch (error) {
      // A token from memory may have expired early: once more with a new one.
      if (!hadValidLaunch ||
          error is! TeachinoAuthException &&
              error is! TeachinoUnexpectedResponseException) {
        rethrow;
      }
      launch = await _currentLaunch(refresh: true);
      courseSwitch = await api.switchCourse(launch, course);
    }
    return api.loginWithToken(courseSwitch.loginToken);
  }
}
