// Copyright (C) 2021 Michael Debertol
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

import 'package:built_collection/built_collection.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

import 'package:dr/dashboard_items.dart';
import 'package:dr/data.dart';
import 'package:dr/reminders/reminder_schedule.dart';
import 'package:dr/utc_date_time.dart';

part 'app_state.g.dart';

const Map<String, String> defaultSubjectNicks = {
  'Deutsch': 'Deu',
  'Mathematik': 'Mat',
  'Latein': 'Lat',
  'Religion': 'Rel',
  'Englisch': 'Eng',
  'Naturwissenschaften': 'Nat',
  'Geschichte': 'Gesch',
  'Italienisch': 'Ita',
  'Bewegung und Sport': 'Sport',
  'Recht und Wirtschaft': 'Rw',
  'Griechisch': 'Gr',
  'FÜ': 'Fü',
};

final Expando<List<String>> _allSubjectsCache =
    Expando<List<String>>('appStateAllSubjects');
final Expando<List<String>> _allTeachersCache =
    Expando<List<String>>('appStateAllTeachers');

bool isDemoUser({required String? url, required String? username}) {
  final normalizedUrl = url?.trim() ?? '';
  return username == 'demo' && normalizedUrl.isEmpty;
}

abstract class AppState implements Built<AppState, AppStateBuilder> {
  DashboardState get dashboardState;
  @BuiltValueField(serialize: false)
  LoginState get loginState;
  NotificationState get notificationState;
  GradesState get gradesState;

  AbsencesState get absencesState;

  @BuiltValueField(serialize: false)
  Config? get config;
  @BuiltValueField(serialize: false)
  bool get noInternet;

  SettingsState get settingsState;

  ProfileState get profileState;
  CalendarState get calendarState;
  CertificateState get certificateState;

  MessagesState get messagesState;

  @BuiltValueField(serialize: false)
  NetworkProtocolState get networkProtocolState;

  @BuiltValueField(serialize: false)
  String? get url;
  static Serializer<AppState> get serializer => _$appStateSerializer;

  bool get isDemo => isDemoUser(url: url, username: loginState.username);

  List<String> extractAllSubjects() {
    final cached = _allSubjectsCache[this];
    if (cached != null) {
      return cached;
    }
    final subjects = <String>{};
    for (final day in calendarState.days.values) {
      for (final hour in day.hours) {
        subjects.add(hour.subject);
      }
    }
    for (final subject in gradesState.subjects) {
      subjects.add(subject.name);
    }
    if (dashboardState.allDays != null) {
      for (final day in dashboardState.allDays!) {
        for (final homework in day.homework) {
          if (homework.label != null) subjects.add(homework.label!);
        }
      }
    }
    final result = List<String>.unmodifiable(subjects);
    _allSubjectsCache[this] = result;
    return result;
  }

  List<String> extractAllTeachers() {
    final cached = _allTeachersCache[this];
    if (cached != null) {
      return cached;
    }
    final teachers = <String>{};
    for (final day in calendarState.days.values) {
      for (final hour in day.hours) {
        for (final teacher in hour.teachers) {
          teachers.add(teacher.fullName);
        }
      }
    }
    final result = List<String>.unmodifiable(teachers);
    _allTeachersCache[this] = result;
    return result;
  }

  factory AppState([Function(AppStateBuilder b)? updates]) = _$AppState;
  AppState._();
  static void _initializeBuilder(AppStateBuilder builder) {
    builder
      ..dashboardState = DashboardStateBuilder()
      ..loginState = LoginStateBuilder()
      ..notificationState = NotificationStateBuilder()
      ..gradesState = GradesStateBuilder()
      ..calendarState = CalendarStateBuilder()
      ..settingsState = SettingsStateBuilder()
      ..certificateState = CertificateStateBuilder()
      ..absencesState = AbsencesStateBuilder()
      ..messagesState = MessagesStateBuilder()
      ..profileState = ProfileStateBuilder()
      ..networkProtocolState = NetworkProtocolStateBuilder()
      ..noInternet = false;
  }
}

abstract class MessagesState
    implements Built<MessagesState, MessagesStateBuilder> {
  BuiltList<Message> get messages;

  int? get showMessage;

  UtcDateTime? get lastFetched;

  static Serializer<MessagesState> get serializer => _$messagesStateSerializer;

  factory MessagesState([Function(MessagesStateBuilder b)? updates]) =
      _$MessagesState;
  MessagesState._();

  static void _initializeBuilder(MessagesStateBuilder builder) {
    builder.messages = ListBuilder();
  }
}

abstract class DashboardState
    implements Built<DashboardState, DashboardStateBuilder> {
  @BuiltValueField(serialize: false)
  bool get loading;
  bool get future;

  BuiltList<HomeworkType>? get blacklist;

  /// Dashboard filters, kept per account so they survive an app restart.
  String? get favoriteSubject;
  bool get showEmptyDays;

  BuiltList<Day>? get allDays;
  static Serializer<DashboardState> get serializer =>
      _$dashboardStateSerializer;

  factory DashboardState([Function(DashboardStateBuilder b)? updates]) =
      _$DashboardState;
  DashboardState._();
  static void _initializeBuilder(DashboardStateBuilder builder) {
    builder
      ..future = true
      ..loading = false
      ..showEmptyDays = true
      ..blacklist = ListBuilder();
  }
}

abstract class LoginState implements Built<LoginState, LoginStateBuilder> {
  bool get loggedIn;
  bool get loading;

  String? get errorMsg;

  String? get username;
  bool get changePassword;
  bool get mustChangePassword;
  BuiltList<void Function()> get callAfterLogin;
  BuiltList<String> get otherAccounts;
  ResetPassState get resetPassState;
  factory LoginState([Function(LoginStateBuilder b)? updates]) = _$LoginState;
  LoginState._();
  static void _initializeBuilder(LoginStateBuilder builder) {
    builder
      ..loggedIn = false
      ..loading = false
      ..changePassword = false
      ..mustChangePassword = true
      ..callAfterLogin = ListBuilder()
      ..resetPassState = ResetPassStateBuilder()
      ..otherAccounts = ListBuilder();
  }
}

abstract class ResetPassState
    implements Built<ResetPassState, ResetPassStateBuilder> {
  String? get message;
  bool get failure;

  String? get token;

  String? get email;

  String? get username;
  factory ResetPassState([Function(ResetPassStateBuilder b)? updates]) =
      _$ResetPassState;
  ResetPassState._();
  static void _initializeBuilder(ResetPassStateBuilder builder) {
    builder.failure = false;
  }
}

abstract class NotificationState
    implements Built<NotificationState, NotificationStateBuilder> {
  BuiltList<Notification>? get notifications;
  UtcDateTime? get lastFetched;

  bool get loading => notifications == null;
  bool get hasNotifications => !loading && notifications!.isNotEmpty;
  static Serializer<NotificationState> get serializer =>
      _$notificationStateSerializer;

  factory NotificationState([Function(NotificationStateBuilder b)? updates]) =
      _$NotificationState;
  // ignore: prefer_const_constructors_in_immutables
  NotificationState._();
}

abstract class Config implements Built<Config, ConfigBuilder> {
  int get userId;
  int get autoLogoutSeconds;
  String get fullName;
  String get imgSource;

  /// School-provided competence_stars_scale; null means unknown.
  int? get competenceStarsScale;

  int? get currentSemesterMaybe;
  bool get isStudentOrParent;

  /// The link of the register's sidebar that opens Teachino; null when the
  /// school does not use it. It names the school, not the user.
  String? get teachinoLaunchUrl;
  static Serializer<Config> get serializer => _$configSerializer;

  factory Config([Function(ConfigBuilder b)? updates]) = _$Config;
  // ignore: prefer_const_constructors_in_immutables
  Config._();
}

abstract class GradesState implements Built<GradesState, GradesStateBuilder> {
  @BuiltValueField(serialize: false)
  bool get loading;
  bool get hasGrades => subjects.isNotEmpty;
  Semester get semester;
  BuiltList<Subject> get subjects;

  /// If unknown: null

  @BuiltValueField(serialize: false)
  Semester? get serverSemester;

  static Serializer<GradesState> get serializer => _$gradesStateSerializer;

  factory GradesState([Function(GradesStateBuilder b)? updates]) =
      _$GradesState;
  GradesState._();
  static void _initializeBuilder(GradesStateBuilder builder) {
    builder
      ..semester = Semester.all.toBuilder()
      ..subjects = ListBuilder()
      ..loading = false;
  }
}

abstract class SubjectTheme
    implements Built<SubjectTheme, SubjectThemeBuilder> {
  int get thick;
  int get color;

  static Serializer<SubjectTheme> get serializer => _$subjectThemeSerializer;

  factory SubjectTheme([Function(SubjectThemeBuilder b)? updates]) =
      _$SubjectTheme;
  SubjectTheme._();
}

abstract class Semester implements Built<Semester, SemesterBuilder> {
  String get name;

  int? get n;
  static final first = _$Semester((b) => b
    ..name = "1. Semester"
    ..n = 1);
  static final second = _$Semester((b) => b
    ..name = "2. Semester"
    ..n = 2);
  static final all = _$Semester((b) => b..name = "Beide Semester");
  static final values = [first, second, all];
  static Serializer<Semester> get serializer => _$semesterSerializer;
  factory Semester([void Function(SemesterBuilder)? updates]) = _$Semester;
  Semester._();
}

abstract class SettingsState
    implements Built<SettingsState, SettingsStateBuilder> {
  String get languageCode;

  /// Disables automatic startup sign-in; kept under its legacy storage name.
  bool get noPasswordSaving;
  bool get noDataSaving;

  /// true = sort grades inside subjects by type;
  ///
  /// false = sort grades inside subjects by date
  bool get typeSorted;
  bool get askWhenDelete;
  bool get showCancelled;
  bool get colorGrades;

  /// Whether the user has switched [colorGrades] off. Its stored value cannot
  /// tell that apart from never having touched it, so the banners of the new
  /// design, which are coloured by default, go by this instead.
  bool get gradeColorsTurnedOff;
  bool get deleteDataOnLogout;
  BuiltMap<String, String> get subjectNicks;
  bool get subjectNicksAutoGenerated;

  // This is not a setting, but relevant for the UI behavior
  // of the settings page and is therefore not serialized
  @BuiltValueField(serialize: false)
  bool get scrollToSubjectNicks;
  @BuiltValueField(serialize: false)
  bool get scrollToGrades;
  @BuiltValueField(serialize: false)
  bool get scrollToCalendarSubstituteSettings;
  bool get showCalendarNicksBar;
  bool get showCalendarSubstituteBar;
  bool get showGradesDiagram;
  bool get showAllSubjectsAverage;
  bool get dashboardMarkNewOrChangedEntries;
  bool get dashboardDeduplicateEntries;

  // whether to color the borders of items in the color specified by subjectThemes
  bool get dashboardColorBorders;
  // whether to color the background of widgets in the calendar in the color specified by subjectThemes
  bool get calendarColorBackground;
  bool get substituteDetectionEnabled;
  bool get calendarSyncEnabled;
  int? get calendarSyncCalendarId;
  bool get dashboardColorTestsInRed;
  bool get amoledMode;

  /// Keeps the previous dashboard, with its app bar, bell and sidebar, instead
  /// of the new design.
  bool get legacyDesign;
  bool get biometricAppLockEnabled;

  /// Whether a notification reminds the user to sign up for the Mensa.
  bool get mensaReminderEnabled;

  /// The local time of that reminder, in minutes after midnight.
  int get mensaReminderMinuteOfDay;

  /// The ISO weekdays (1 = Monday) of that reminder; never empty.
  BuiltList<int> get mensaReminderWeekdays;

  /// What tapping that reminder opens; empty means the dashboard.
  String get mensaReminderUrl;

  /// Whether notifications remind of upcoming tests, exams and homework, as
  /// far as [examRemindersEnabled], [testRemindersEnabled] and
  /// [homeworkRemindersEnabled] allow.
  bool get assessmentRemindersEnabled;

  /// Whether to remind of exams, school work and other assessments that are
  /// not tests.
  bool get examRemindersEnabled;

  /// Whether to remind of tests.
  bool get testRemindersEnabled;

  /// Whether to remind of homework that is not ticked off, the day before.
  bool get homeworkRemindersEnabled;

  /// How many days before an assessment to remind of it.
  BuiltList<int> get assessmentReminderDays;

  /// The local time of those reminders, in minutes after midnight.
  int get assessmentReminderMinuteOfDay;

  /// Local learning-plan state, keyed by the stable dashboard assessment id.
  /// Values are compact strings of completed phase ids so the state remains
  /// serializable together with the user's other settings.
  BuiltMap<String, String> get assessmentStudyProgress;

  /// Learner-supplied material notes for an assessment.
  BuiltMap<String, String> get assessmentStudyNotes;

  /// JSON metadata for files copied into this app's private local storage.
  BuiltMap<String, String> get assessmentStudyAttachments;

  /// User-edited learning phases, encoded as JSON per assessment.
  BuiltMap<String, String> get assessmentStudyPhases;

  /// Whether any learning notes are set. They belong to the signed-in account
  /// only, see StudyDataService.
  bool get hasStudyData =>
      assessmentStudyProgress.isNotEmpty ||
      assessmentStudyNotes.isNotEmpty ||
      assessmentStudyAttachments.isNotEmpty ||
      assessmentStudyPhases.isNotEmpty;
  BuiltMap<String, SubjectTheme> get subjectThemes;
  BuiltList<String> get ignoreForGradesAverage;
  BuiltList<String> get favoriteSubjects;

  /// Whether the summary cards at the top of the dashboard are shown at all.
  /// Turning them off keeps [dashboardItems] for when they come back (#183).
  bool get showDashboardWidgets;

  /// Ordered visible summary cards; an empty list intentionally hides all.
  BuiltList<String> get dashboardItems;

  /// Stable widget IDs to desired column spans (1 = half, 2 = full).
  /// Absent entries use the original automatic layout.
  BuiltMap<String, int> get dashboardItemSpans;
  BuiltMap<String, BuiltList<String>> get substitutePrimaryTeachers;
  BuiltList<String> get substituteKnownTeachers;
  BuiltList<String> get substitutePrimaryTeachersLockedSubjects;

  // Whether to fully expand the drawer if in tablet mode
  // if not, only the icons are shown
  bool get drawerFullyExpanded;

  factory SettingsState([Function(SettingsStateBuilder b)? updates]) =
      _$SettingsState;
  SettingsState._();
  static Serializer<SettingsState> get serializer => _$settingsStateSerializer;
  static void _initializeBuilder(SettingsStateBuilder builder) {
    builder
      ..languageCode = 'de'
      ..noPasswordSaving = false
      ..noDataSaving = false
      ..typeSorted = false
      ..askWhenDelete = false
      ..showCancelled = false
      ..colorGrades = false
      ..gradeColorsTurnedOff = false
      ..deleteDataOnLogout = false
      ..subjectNicks = MapBuilder<String, String>(defaultSubjectNicks)
      ..subjectNicksAutoGenerated = false
      ..showCalendarNicksBar = true
      ..showCalendarSubstituteBar = true
      ..showGradesDiagram = true
      ..showAllSubjectsAverage = true
      ..dashboardMarkNewOrChangedEntries = true
      ..dashboardDeduplicateEntries = true
      ..subjectThemes = MapBuilder<String, SubjectTheme>()
      ..drawerFullyExpanded = true
      ..ignoreForGradesAverage = ListBuilder()
      ..favoriteSubjects = ListBuilder()
      ..showDashboardWidgets = true
      ..dashboardItems = ListBuilder<String>(defaultDashboardItems)
      ..dashboardItemSpans = MapBuilder<String, int>()
      ..dashboardColorBorders = false
      ..calendarColorBackground = false
      ..substituteDetectionEnabled = true
      ..calendarSyncEnabled = false
      ..calendarSyncCalendarId = null
      ..dashboardColorTestsInRed = true
      ..amoledMode = false
      ..legacyDesign = false
      ..biometricAppLockEnabled = false
      ..mensaReminderEnabled = false
      ..mensaReminderMinuteOfDay = 7 * 60 + 30
      ..mensaReminderWeekdays = ListBuilder<int>(defaultMensaReminderWeekdays)
      ..mensaReminderUrl = ''
      ..assessmentRemindersEnabled = false
      ..examRemindersEnabled = true
      ..testRemindersEnabled = true
      ..homeworkRemindersEnabled = false
      ..assessmentReminderDays = ListBuilder<int>(defaultAssessmentReminderDays)
      ..assessmentReminderMinuteOfDay = defaultAssessmentReminderMinuteOfDay
      ..assessmentStudyProgress = MapBuilder<String, String>()
      ..assessmentStudyNotes = MapBuilder<String, String>()
      ..assessmentStudyAttachments = MapBuilder<String, String>()
      ..assessmentStudyPhases = MapBuilder<String, String>()
      ..substitutePrimaryTeachers =
          MapBuilder<String, BuiltList<String>>(<String, BuiltList<String>>{})
      ..substituteKnownTeachers = ListBuilder<String>()
      ..substitutePrimaryTeachersLockedSubjects = ListBuilder<String>()
      ..scrollToGrades = false
      ..scrollToSubjectNicks = false
      ..scrollToCalendarSubstituteSettings = false;
  }
}

abstract class ProfileState
    implements Built<ProfileState, ProfileStateBuilder> {
  factory ProfileState([Function(ProfileStateBuilder b)? updates]) =
      _$ProfileState;
  ProfileState._();
  static Serializer<ProfileState> get serializer => _$profileStateSerializer;

  String? get email;
  String? get username;
  String? get roleName;
  String? get name;
  String? get picture;
  String? get codiceFiscale;
  bool? get sendNotificationEmails;
}

abstract class AbsencesState
    implements Built<AbsencesState, AbsencesStateBuilder> {
  factory AbsencesState([Function(AbsencesStateBuilder b)? updates]) =
      _$AbsencesState;
  AbsencesState._();
  static Serializer<AbsencesState> get serializer => _$absencesStateSerializer;

  @BuiltValueField(serialize: false)
  bool get loading;
  @BuiltValueField(serialize: false)
  bool get loadFailed;
  AbsenceStatistic? get statistic;
  bool get canEdit;
  BuiltList<AbsenceGroup> get absences;
  BuiltList<FutureAbsence> get futureAbsences;

  UtcDateTime? get lastFetched;

  static void _initializeBuilder(AbsencesStateBuilder builder) {
    builder
      ..loading = false
      ..loadFailed = false
      ..canEdit = false
      ..absences = ListBuilder<AbsenceGroup>()
      ..futureAbsences = ListBuilder<FutureAbsence>();
  }
}

abstract class CalendarState
    implements Built<CalendarState, CalendarStateBuilder> {
  BuiltMap<UtcDateTime, CalendarDay> get days;
  BuiltSet<int> get prefetchedSchoolYears;

  @BuiltValueField(serialize: false)
  UtcDateTime? get currentMonday;
  @BuiltValueField(serialize: false)
  CalendarSelection? get selection;

  Iterable<CalendarDay> get currentDays {
    return daysForWeek(currentMonday!);
  }

  Iterable<CalendarDay> daysForWeek(UtcDateTime monday) {
    return days.values.where((d) {
      final date = UtcDateTime(d.date.year, d.date.month, d.date.day);
      return !date.isBefore(monday) &&
          date.isBefore(monday.add(const Duration(days: 7)));
    });
  }

  factory CalendarState([Function(CalendarStateBuilder b)? updates]) =
      _$CalendarState;
  CalendarState._();
  static Serializer<CalendarState> get serializer => _$calendarStateSerializer;
  static void _initializeBuilder(CalendarStateBuilder builder) {
    builder
      ..days = MapBuilder<UtcDateTime, CalendarDay>()
      ..prefetchedSchoolYears = SetBuilder<int>();
  }
}

abstract class CalendarSelection
    implements Built<CalendarSelection, CalendarSelectionBuilder> {
  UtcDateTime get date;
  int? get hour;

  factory CalendarSelection([Function(CalendarSelectionBuilder b)? updates]) =
      _$CalendarSelection;
  CalendarSelection._();
  static Serializer<CalendarSelection> get serializer =>
      _$calendarSelectionSerializer;
}

abstract class CertificateState
    implements Built<CertificateState, CertificateStateBuilder> {
  String? get html;
  UtcDateTime? get lastFetched;

  factory CertificateState([void Function(CertificateStateBuilder)? updates]) =
      _$CertificateState;
  CertificateState._();
  static Serializer<CertificateState> get serializer =>
      _$certificateStateSerializer;
}

abstract class NetworkProtocolState
    implements Built<NetworkProtocolState, NetworkProtocolStateBuilder> {
  BuiltList<NetworkProtocolItem> get items;

  factory NetworkProtocolState(
          [Function(NetworkProtocolStateBuilder b)? updates]) =
      _$NetworkProtocolState;
  NetworkProtocolState._();

  static void _initializeBuilder(NetworkProtocolStateBuilder builder) {
    builder.items = ListBuilder();
  }
}

abstract class NetworkProtocolItem
    implements Built<NetworkProtocolItem, NetworkProtocolItemBuilder> {
  String get address;
  String get parameters;
  String get response;

  factory NetworkProtocolItem(
          [Function(NetworkProtocolItemBuilder b)? updates]) =
      _$NetworkProtocolItem;
  NetworkProtocolItem._();
}
