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

// The data of the Teachino integration. Only the fields of the verified
// queries are read, and every one of them may be missing: the answers of
// Teachino are parsed defensively.
//
// Tokens, codes and session ids are kept in memory only (the student code
// excepted, see TeachinoSecretStore) and never appear in toString.

import 'package:dr/teachino/teachino_parsing.dart';
import 'package:flutter/foundation.dart';

String? _string(Object? value) {
  if (value is String) return value;
  if (value is num) return value.toString();
  return null;
}

String? _id(Object? value) {
  final string = _string(value)?.trim();
  return string == null || string.isEmpty ? null : string;
}

int _count(Object? value) => value is num && value.isFinite && value > 0
    ? value.toInt()
    : value is String
        ? int.tryParse(value) ?? 0
        : 0;

List<Object?> _list(Object? value) => value is List ? value : const [];

/// Where the register's login page sends the user back to Teachino (step 1).
@immutable
class TeachinoRegisterLogin {
  const TeachinoRegisterLogin({
    required this.clientId,
    required this.redirectUrl,
  });

  final String clientId;
  final String redirectUrl;

  @override
  String toString() => 'TeachinoRegisterLogin(<redacted>)';
}

/// A course of the student as the register lists it to Teachino (step 3).
@immutable
class TeachinoCourseRef {
  const TeachinoCourseRef({
    required this.name,
    required this.teacherName,
    required this.classId,
    required this.subjectId,
    required this.schoolyear,
  });

  /// Null without the ids that open the course.
  static TeachinoCourseRef? fromJson(Map<dynamic, dynamic> json) {
    final classId = _id(json['classId']);
    final subjectId = _id(json['subjectId']);
    final schoolyear = _id(json['schoolyear']);
    if (classId == null || subjectId == null || schoolyear == null) {
      return null;
    }
    return TeachinoCourseRef(
      name: _string(json['name'])?.trim() ?? '',
      teacherName: _string(json['teacherName'])?.trim() ?? '',
      classId: classId,
      subjectId: subjectId,
      schoolyear: schoolyear,
    );
  }

  final String name, teacherName, classId, subjectId, schoolyear;

  /// What tells courses apart, also in the secure storage.
  String get key => '$classId|$subjectId|$schoolyear';

  @override
  bool operator ==(Object other) =>
      other is TeachinoCourseRef &&
      other.key == key &&
      other.name == name &&
      other.teacherName == teacherName;

  @override
  int get hashCode => Object.hash(key, name, teacherName);

  @override
  String toString() => 'TeachinoCourseRef($key)';
}

/// The courses of the student and the token that opens them (step 3). The
/// token is valid until [expiresAt].
@immutable
class TeachinoLaunch {
  const TeachinoLaunch({
    required this.token,
    required this.tenantId,
    required this.school,
    required this.courses,
    required this.expiresAt,
  });

  final String token;
  final String? tenantId, school;
  final List<TeachinoCourseRef> courses;
  final DateTime expiresAt;

  /// Whether the token may still be used at [now], with a minute to spare for
  /// the requests that follow.
  bool isValidAt(DateTime now) =>
      now.add(const Duration(minutes: 1)).isBefore(expiresAt);

  @override
  String toString() =>
      'TeachinoLaunch(${courses.length} courses, token <redacted>)';
}

/// Where switching to a course leads (step 4).
@immutable
class TeachinoCourseSwitch {
  const TeachinoCourseSwitch({
    required this.accessCode,
    required this.loginToken,
  });

  final String accessCode;
  final String loginToken;

  @override
  String toString() => 'TeachinoCourseSwitch(<redacted>)';
}

/// A signed-in student of one course (step 5): what the queries need.
@immutable
class TeachinoStudentSession {
  const TeachinoStudentSession({
    required this.sessionId,
    required this.courseId,
    required this.courseAccessCode,
    required this.courseName,
    required this.studentCode,
  });

  /// Null unless the answer has the session, the course and its code.
  static TeachinoStudentSession? fromJson(Object? json) {
    if (json is! Map) return null;
    final sessionId = _id(json['sessionId']);
    final courseId = _id(json['courseId']);
    final accessCode = _id(json['courseAccessCode']);
    if (sessionId == null || courseId == null || accessCode == null) {
      return null;
    }
    return TeachinoStudentSession(
      sessionId: sessionId,
      courseId: courseId,
      courseAccessCode: accessCode,
      courseName: _string(json['courseName'])?.trim() ?? '',
      studentCode: _id(json['studentCode']),
    );
  }

  final String sessionId, courseId, courseAccessCode, courseName;

  /// The reusable code of the student in this course. Only the sign-in with
  /// a login token returns it.
  final String? studentCode;

  @override
  String toString() => 'TeachinoStudentSession(<redacted>)';
}

/// How much content a material or item has.
@immutable
class TeachinoContentStatistics {
  const TeachinoContentStatistics({
    this.fileCount = 0,
    this.imageCount = 0,
    this.linkCount = 0,
    this.noteCount = 0,
    this.interactiveAssignmentCount = 0,
  });

  factory TeachinoContentStatistics.fromJson(Object? json) {
    if (json is! Map) return const TeachinoContentStatistics();
    return TeachinoContentStatistics(
      fileCount: _count(json['fileCount']),
      imageCount: _count(json['imageCount']),
      linkCount: _count(json['linkCount']),
      noteCount: _count(json['noteCount']),
      interactiveAssignmentCount: _count(json['interactiveAssignmentCount']),
    );
  }

  final int fileCount,
      imageCount,
      linkCount,
      noteCount,
      interactiveAssignmentCount;

  bool get isEmpty =>
      fileCount +
          imageCount +
          linkCount +
          noteCount +
          interactiveAssignmentCount ==
      0;
}

/// A course as Teachino shows it (query `Course`).
@immutable
class TeachinoCourse {
  const TeachinoCourse({
    required this.id,
    required this.name,
    required this.shortName,
    required this.backgroundColor,
    required this.foregroundColor,
    required this.studentAiRestricted,
    required this.features,
  });

  /// Null when [data] has no `publicCourse`.
  static TeachinoCourse? fromQueryData(Object? data) {
    if (data is! Map) return null;
    final course = data['publicCourse'];
    if (course is! Map) return null;
    return TeachinoCourse(
      id: _id(course['id']) ?? '',
      name: _string(course['name'])?.trim() ?? '',
      shortName: _string(course['shortName'])?.trim() ?? '',
      backgroundColor: parseTeachinoColor(course['backgroundColor']),
      foregroundColor: parseTeachinoColor(course['foregroundColor']),
      studentAiRestricted: course['studentAiRestricted'] == true,
      features: {
        for (final feature in _list(data['publicCourseFeatures']))
          if (feature is Map && _id(feature['key']) != null)
            _id(feature['key'])!,
      },
    );
  }

  final String id, name, shortName;

  /// ARGB, or null when Teachino gave none or one the app cannot read.
  final int? backgroundColor, foregroundColor;
  final bool studentAiRestricted;
  final Set<String> features;
}

/// A material of a folder.
@immutable
class TeachinoMaterial {
  const TeachinoMaterial({
    required this.id,
    required this.name,
    required this.icon,
    required this.position,
    required this.statistics,
  });

  static TeachinoMaterial? fromJson(Object? json) {
    if (json is! Map) return null;
    final material = json['material'];
    if (material is! Map) return null;
    return TeachinoMaterial(
      id: _id(json['id']) ?? _id(material['id']) ?? '',
      name: _string(material['name'])?.trim() ?? '',
      icon: _string(material['icon']),
      position: material['position'] is num
          ? (material['position'] as num).toDouble()
          : null,
      statistics:
          TeachinoContentStatistics.fromJson(material['contentStatistics']),
    );
  }

  final String id, name;
  final String? icon;
  final double? position;
  final TeachinoContentStatistics statistics;
}

/// A folder of a course with its materials (query `CourseFolders`).
@immutable
class TeachinoFolder {
  const TeachinoFolder({
    required this.id,
    required this.name,
    required this.usage,
    required this.materialCount,
    required this.materials,
  });

  static TeachinoFolder? fromJson(Object? json) {
    if (json is! Map) return null;
    final folder = json['folder'];
    final materials = [
      for (final item in _list(json['courseMaterials']))
        if (TeachinoMaterial.fromJson(item) case final material?) material,
    ];
    // In the order of the teacher; those without a position after them.
    final indexed = materials.indexed.toList()
      ..sort((a, b) {
        final pa = a.$2.position, pb = b.$2.position;
        if (pa != null && pb != null && pa != pb) return pa.compareTo(pb);
        if (pa != null && pb == null) return -1;
        if (pa == null && pb != null) return 1;
        return a.$1.compareTo(b.$1);
      });
    return TeachinoFolder(
      id: _id(json['id']) ?? '',
      name: folder is Map ? _string(folder['name'])?.trim() ?? '' : '',
      usage: folder is Map ? _string(folder['usage']) : null,
      materialCount: _count(json['materialCount']),
      materials: [for (final (_, material) in indexed) material],
    );
  }

  static List<TeachinoFolder> listFromQueryData(Object? data) {
    if (data is! Map) return const [];
    return [
      for (final item in _list(data['publicCourseFolders']))
        if (TeachinoFolder.fromJson(item) case final folder?) folder,
    ];
  }

  final String id, name;
  final String? usage;
  final int materialCount;
  final List<TeachinoMaterial> materials;
}

/// Something on a day of the course's calendar.
@immutable
sealed class TeachinoCalendarEvent {
  const TeachinoCalendarEvent({required this.id});

  static TeachinoCalendarEvent? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = _id(json['id']) ?? '';
    switch (json['__typename']) {
      case 'CalendarNote':
        final note = _string(json['note'])?.trim() ?? '';
        return TeachinoCalendarNote(id: id, note: note);
      case 'ItemInstance':
        final item = json['item'];
        if (item is! Map) return TeachinoUnknownEvent(id: id, type: null);
        return TeachinoCalendarItem(
          id: id,
          name: _string(item['name'])?.trim() ?? '',
          icon: _string(item['icon']),
          statistics:
              TeachinoContentStatistics.fromJson(item['contentStatistics']),
        );
      default:
        return TeachinoUnknownEvent(id: id, type: _string(json['__typename']));
    }
  }

  final String id;
}

/// A note of the teacher on a day.
final class TeachinoCalendarNote extends TeachinoCalendarEvent {
  const TeachinoCalendarNote({required super.id, required this.note});

  final String note;
}

/// A material planned for a day.
final class TeachinoCalendarItem extends TeachinoCalendarEvent {
  const TeachinoCalendarItem({
    required super.id,
    required this.name,
    required this.icon,
    required this.statistics,
  });

  final String name;
  final String? icon;
  final TeachinoContentStatistics statistics;
}

/// An event of a kind the app does not know yet.
final class TeachinoUnknownEvent extends TeachinoCalendarEvent {
  const TeachinoUnknownEvent({required super.id, required this.type});

  final String? type;
}

/// A day of the course's calendar (query `PublicCalendarDaysQuery`).
@immutable
class TeachinoCalendarDay {
  const TeachinoCalendarDay({
    required this.id,
    required this.day,
    required this.periodName,
    required this.events,
  });

  /// Null without a readable day (`YYYY-MM-DD`).
  static TeachinoCalendarDay? fromJson(Object? json) {
    if (json is! Map) return null;
    final day = _parseDay(_string(json['day']));
    if (day == null) return null;
    final period = json['periodCourse'];
    return TeachinoCalendarDay(
      id: _id(json['id']) ?? '',
      day: day,
      periodName: period is Map
          ? (_string(period['shortName'])?.trim().isNotEmpty ?? false)
              ? _string(period['shortName'])!.trim()
              : _string(period['name'])?.trim()
          : null,
      events: [
        for (final item in _list(json['calendarEvents']))
          if (TeachinoCalendarEvent.fromJson(item) case final event?) event,
      ],
    );
  }

  /// The days with something on them, in order.
  static List<TeachinoCalendarDay> listFromQueryData(Object? data) {
    if (data is! Map) return const [];
    return [
      for (final item in _list(data['publicCourseCalendarDays']))
        if (TeachinoCalendarDay.fromJson(item) case final day?)
          if (day.events.isNotEmpty) day,
    ]..sort((a, b) => a.day.compareTo(b.day));
  }

  static DateTime? _parseDay(String? value) {
    if (value == null) return null;
    final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(value.trim());
    if (match == null) return null;
    final year = int.parse(match.group(1)!);
    final month = int.parse(match.group(2)!);
    final day = int.parse(match.group(3)!);
    final date = DateTime.utc(year, month, day);
    // 2026-02-31 is not a day.
    if (date.month != month || date.day != day) return null;
    return date;
  }

  final String id;

  /// The day at midnight UTC.
  final DateTime day;

  /// The lesson the day belongs to, when Teachino names one.
  final String? periodName;
  final List<TeachinoCalendarEvent> events;
}

/// What the page of a course shows.
@immutable
class TeachinoCourseContent {
  const TeachinoCourseContent({
    required this.course,
    required this.folders,
    required this.calendarDays,
  });

  final TeachinoCourse course;
  final List<TeachinoFolder> folders;
  final List<TeachinoCalendarDay> calendarDays;

  /// The folders with at least one material.
  List<TeachinoFolder> get foldersWithMaterials => [
        for (final folder in folders)
          if (folder.materials.isNotEmpty) folder
      ];

  bool get isEmpty => foldersWithMaterials.isEmpty && calendarDays.isEmpty;
}
