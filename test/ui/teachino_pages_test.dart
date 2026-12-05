import 'package:built_collection/built_collection.dart';
import 'package:dr/app_state.dart';
import 'package:dr/container/days_container.dart';
import 'package:dr/container/extras_page_container.dart';
import 'package:dr/data.dart';
import 'package:dr/i18n/app_localizations.dart';
import 'package:dr/main.dart' show scaffoldKey;
import 'package:dr/middleware/middleware.dart';
import 'package:dr/teachino/teachino_api.dart';
import 'package:dr/teachino/teachino_models.dart';
import 'package:dr/teachino/teachino_repository.dart';
import 'package:dr/ui/app_navigation.dart';
import 'package:dr/ui/extras_page.dart';
import 'package:dr/ui/teachino/teachino_pages.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/test_harness.dart';

const _launchUrl =
    'https://api.app.teachino.io/digreg/main?tenant_id=testschool&school=Test';

const _math = TeachinoCourseRef(
  name: 'Mathematik 3A',
  teacherName: 'Teacher One',
  classId: '1',
  subjectId: '2',
  schoolyear: '2026/2027',
);
const _latin = TeachinoCourseRef(
  name: 'Latein',
  teacherName: 'Teacher Two',
  classId: '1',
  subjectId: '3',
  schoolyear: '2026/2027',
);

const _course = TeachinoCourse(
  id: 'c',
  name: 'Mathematik 3A',
  shortName: 'M',
  backgroundColor: 0xFF1E88E5,
  foregroundColor: 0xFFFFFFFF,
  studentAiRestricted: false,
  features: {},
);

class _FakeSource implements TeachinoDataSource {
  Object? coursesError;
  List<TeachinoCourseRef> courses = const [_math, _latin];
  Object? contentError;
  TeachinoCourseContent content = const TeachinoCourseContent(
    course: _course,
    folders: [],
    calendarDays: [],
  );
  final known = <String, TeachinoCourse>{};
  int courseLoads = 0;
  final refreshes = <bool>[];

  @override
  Future<List<TeachinoCourseRef>> loadCourses({bool refresh = false}) async {
    courseLoads++;
    refreshes.add(refresh);
    final error = coursesError;
    if (error != null) throw error;
    return courses;
  }

  @override
  TeachinoCourse? knownCourse(TeachinoCourseRef course) => known[course.key];

  @override
  Future<TeachinoCourseContent> loadCourseContent(
      TeachinoCourseRef course) async {
    final error = contentError;
    if (error != null) throw error;
    known[course.key] = content.course;
    return content;
  }
}

AppState _state({String? teachinoLaunchUrl}) => AppState((b) {
      b.dashboardState.allDays = ListBuilder<Day>();
      b.loginState
        ..loggedIn = true
        ..username = 'anna';
      b.settingsState.languageCode = 'de';
      b.config = Config((c) => c
        ..userId = 1
        ..autoLogoutSeconds = 300
        ..fullName = 'Anna'
        ..imgSource = ''
        ..isStudentOrParent = true
        ..teachinoLaunchUrl = teachinoLaunchUrl).toBuilder();
    });

Future<void> _pump(
  WidgetTester tester,
  Widget page, {
  Pages selected = Pages.teachino,
  String? teachinoLaunchUrl,
}) async {
  tester.view.physicalSize = const Size(412, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final store = createStore(
    initialState: _state(teachinoLaunchUrl: teachinoLaunchUrl),
    newDesign: true,
  );
  await pumpApp(tester, store: store, home: DaysContainer());
  await settleFor(tester);
  scaffoldKey!.currentState!.selectContentWidget(page, selected);
  await settleFor(tester, duration: const Duration(milliseconds: 500));
}

String _text(WidgetTester tester, String key,
        {Map<String, String> args = const {}}) =>
    tester.element(find.byType(Scaffold).first).l10n.text(key, args: args);

void main() {
  setUp(() async {
    await bootstrapTestEnvironment();
  });

  tearDown(() async {
    await resetTestState();
  });

  group('the Extras entry', () {
    testWidgets('is missing for a school without Teachino', (tester) async {
      await _pump(tester, const ExtrasPageContainer(), selected: Pages.extras);
      expect(find.byType(ExtrasPage), findsOneWidget);
      expect(find.byKey(const Key('extras-teachino')), findsNothing);
    });

    testWidgets('is the last entry when the school has Teachino',
        (tester) async {
      await _pump(tester, const ExtrasPageContainer(),
          selected: Pages.extras, teachinoLaunchUrl: _launchUrl);
      final entry = find.byKey(const Key('extras-teachino'));
      expect(entry, findsOneWidget);
      expect(
          tester.getRect(entry).top,
          greaterThan(tester
              .getRect(find.byKey(const Key('extras-course-materials')))
              .top));
      expect(find.text('Teachino'), findsOneWidget);
    });

    testWidgets('opens the page it was given', (tester) async {
      var opened = 0;
      await _pump(
        tester,
        ExtrasPage(
          showClassRegister: () {},
          showHomeworkSummary: () {},
          showCertificate: () {},
          showAbsences: () {},
          showCourseMaterials: () {},
          showTeachino: () => opened++,
        ),
        selected: Pages.extras,
      );
      await tester.tap(find.byKey(const Key('extras-teachino')));
      await tester.pump();
      expect(opened, 1);
    });
  });

  group('the courses', () {
    testWidgets('are listed with teacher and school year', (tester) async {
      final source = _FakeSource();
      await _pump(tester, TeachinoCoursesPage(dataSource: source));

      expect(find.text('Mathematik 3A'), findsOneWidget);
      expect(find.text('Latein'), findsOneWidget);
      expect(find.text('Teacher One · 2026/2027'), findsOneWidget);
      expect(source.refreshes, [false]);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a course opens its page, then shows its colors',
        (tester) async {
      final source = _FakeSource()
        ..content = TeachinoCourseContent(
          course: _course,
          folders: const [
            TeachinoFolder(
              id: 'f',
              name: 'Bruchrechnen',
              usage: null,
              materialCount: 1,
              materials: [
                TeachinoMaterial(
                  id: 'm',
                  name: 'Arbeitsblatt',
                  icon: null,
                  position: 0,
                  statistics: TeachinoContentStatistics(fileCount: 2),
                ),
              ],
            ),
            TeachinoFolder(
                id: 'e',
                name: 'Leer',
                usage: null,
                materialCount: 0,
                materials: []),
          ],
          calendarDays: [
            TeachinoCalendarDay(
              id: 'd',
              day: DateTime.utc(2026, 12, 7),
              periodName: null,
              events: const [
                TeachinoCalendarNote(id: 'n', note: 'Lineal mitbringen'),
                TeachinoUnknownEvent(id: 'u', type: 'Future'),
              ],
            ),
          ],
        );
      await _pump(tester, TeachinoCoursesPage(dataSource: source));

      await tester.tap(find.byKey(ValueKey('teachino-course-${_math.key}')));
      await settleFor(tester, duration: const Duration(milliseconds: 600));

      expect(find.byType(TeachinoCoursePage), findsOneWidget);
      expect(find.byType(BackButton), findsOneWidget);
      final banner = tester
          .widget<Container>(find.byKey(const Key('teachino-course-banner')));
      expect(
          (banner.decoration! as BoxDecoration).color, const Color(0xFF1E88E5));
      expect(find.text('Lineal mitbringen'), findsOneWidget);
      expect(
          find.text(_text(tester, 'teachino.event.unknown')), findsOneWidget);
      expect(find.text('Bruchrechnen'), findsOneWidget);
      expect(find.text('Arbeitsblatt'), findsOneWidget);
      expect(
          find.text(
              _text(tester, 'teachino.stats.files', args: {'count': '2'})),
          findsOneWidget);
      // A folder without materials is not shown.
      expect(find.text('Leer'), findsNothing);
      expect(tester.takeException(), isNull);

      await tester.tap(find.byType(BackButton));
      await settleFor(tester, duration: const Duration(milliseconds: 600));
      expect(find.byType(TeachinoCoursePage), findsNothing);
      // The badge of the course now has its colors and short name.
      expect(
        find.descendant(
          of: find.byKey(ValueKey('teachino-course-${_math.key}')),
          matching: find.text('M'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('a course without content says so', (tester) async {
      await _pump(
          tester, TeachinoCoursePage(course: _math, dataSource: _FakeSource()));
      expect(find.byKey(const Key('teachino-course-empty')), findsOneWidget);
      expect(find.byKey(const Key('teachino-calendar-heading')), findsNothing);
      expect(find.byKey(const Key('teachino-folders-heading')), findsNothing);
    });

    testWidgets('no courses is an empty state', (tester) async {
      await _pump(
          tester, TeachinoCoursesPage(dataSource: _FakeSource()..courses = []));
      expect(find.byKey(const Key('teachino-empty')), findsOneWidget);
    });

    testWidgets('a school without Teachino cannot retry', (tester) async {
      await _pump(
        tester,
        TeachinoCoursesPage(
          dataSource: _FakeSource()
            ..coursesError = const TeachinoNotAvailableException(),
        ),
      );
      expect(find.byKey(const Key('teachino-error')), findsOneWidget);
      expect(find.text(_text(tester, 'teachino.notAvailable.body')),
          findsOneWidget);
      expect(find.text(_text(tester, 'common.retry')), findsNothing);
    });

    testWidgets('an error shows a fixed text and retries', (tester) async {
      final source = _FakeSource()
        ..coursesError = const TeachinoNetworkException(TeachinoStep.launch);
      await _pump(tester, TeachinoCoursesPage(dataSource: source));

      expect(
          find.text(_text(tester, 'teachino.error.network')), findsOneWidget);
      expect(find.textContaining('TeachinoNetworkException'), findsNothing);

      source.coursesError = null;
      await tester.tap(find.text(_text(tester, 'common.retry')));
      await settleFor(tester);
      expect(find.text('Latein'), findsOneWidget);
      expect(source.refreshes, [false, true]);
    });

    testWidgets('a failed refresh keeps the courses', (tester) async {
      final source = _FakeSource();
      await _pump(tester, TeachinoCoursesPage(dataSource: source));
      source.coursesError = const TeachinoRegisterException();
      await tester.tap(find.byKey(const Key('teachino-refresh')));
      await settleFor(tester);

      expect(find.text('Latein'), findsOneWidget);
      expect(find.byKey(const Key('teachino-refresh-failed')), findsOneWidget);
    });

    testWidgets('a course that fails to load can be retried', (tester) async {
      final source = _FakeSource()
        ..contentError = const TeachinoAuthException(TeachinoStep.course);
      await _pump(
          tester, TeachinoCoursePage(course: _math, dataSource: source));
      expect(find.byKey(const Key('teachino-course-error')), findsOneWidget);
      expect(
          find.text(_text(tester, 'teachino.error.session')), findsOneWidget);

      source.contentError = null;
      await tester.tap(find.text(_text(tester, 'common.retry')));
      await settleFor(tester);
      expect(find.byKey(const Key('teachino-course-empty')), findsOneWidget);
    });
  });

  test('Teachino belongs to Extras and is not offered on the web', () {
    expect(destinationOf(Pages.teachino), AppDestination.extras);
    expect(isExtrasChild(Pages.teachino), isTrue);
    expect(isTopLevelPage(Pages.teachino), isFalse);
    // The tests run natively; the web build has no Teachino entry.
    expect(teachinoSupported, isTrue);
  });
}
