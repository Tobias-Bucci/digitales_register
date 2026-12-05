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
import 'package:collection/collection.dart';
import 'package:dr/actions/app_actions.dart';
import 'package:dr/app_state.dart';
import 'package:dr/container/days_container.dart'
    show AttachmentCallback, DaysViewModel;
import 'package:dr/data.dart';
import 'package:dr/i18n/app_localizations.dart';
import 'package:dr/reminders/local_reminder_assessments.dart';
import 'package:dr/subject_abbreviation.dart';
import 'package:dr/theme/app_palette.dart';
import 'package:dr/ui/committed_deleteable.dart';
import 'package:dr/ui/days.dart';
import 'package:dr/ui/glass_page.dart' show GlassPanel;
import 'package:dr/ui/glass_surface.dart';
import 'package:dr/ui/grade_colors.dart';
import 'package:dr/ui/linkified_text.dart';
import 'package:dr/ui/notepad_mark.dart';
import 'package:dr/ui/settings_page_new.dart' show SettingsSheetActions;
import 'package:dr/util.dart';
import 'package:flutter/material.dart';
import 'package:flutter_built_redux/flutter_built_redux.dart';
import 'package:scroll_to_index/scroll_to_index.dart';

/// The height of one row. With its gap that is a pitch of 48, about 2.3 times
/// denser than the cards of the legacy list.
const compactRowHeight = 44.0;
const _rowGap = 4.0;

/// How many of the entries that can be ticked off are done.
({int done, int total}) dayProgress(Day day) {
  final checkable = day.homework.where((homework) => homework.checkable);
  return (
    done: checkable.where((homework) => homework.checked).length,
    total: checkable.length,
  );
}

/// Below this width the heading has no room for the words of the progress next
/// to the date and the add button.
const _shortProgressBelowWidth = 380.0;

/// The date above the entries of a day: a step above the 16 of `titleMedium`,
/// so the days stand out from the rows below them.
const _dayHeadingFontSize = 18.0;

/// The date of a day in its heading, at [_dayHeadingFontSize] where it fits.
///
/// A long date such as "Morgen, Donnerstag 10. Dezember" does not fit at that
/// size next to the progress on a phone; it then keeps the 16 of
/// `titleMedium` instead of losing its month to the ellipsis.
class _DayHeadingText extends StatelessWidget {
  const _DayHeadingText(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final base = Theme.of(context)
        .textTheme
        .titleMedium
        ?.copyWith(fontWeight: FontWeight.w600);
    final large = base?.copyWith(fontSize: _dayHeadingFontSize);
    return LayoutBuilder(builder: (context, constraints) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: large),
        maxLines: 1,
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
        locale: Localizations.maybeLocaleOf(context),
      )..layout();
      final fits = painter.width <= constraints.maxWidth;
      painter.dispose();
      return Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: fits ? large : base,
      );
    });
  }
}

/// The quiet line between two days of the compact list.
///
/// A hairline as wide as the rows that fades out towards both ends, so it
/// separates the days without framing them. Only ever placed between two days.
class DaySeparator extends StatelessWidget {
  const DaySeparator({super.key});

  /// The space it takes, the line in its middle.
  static const double extent = 20;

  @override
  Widget build(BuildContext context) {
    final line = Theme.of(context).colorScheme.outlineVariant;
    return SizedBox(
      height: extent,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: DesignTokens.gutter),
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  line.withValues(alpha: 0),
                  line,
                  line,
                  line.withValues(alpha: 0),
                ],
                stops: const [0, 0.25, 0.75, 1],
              ),
            ),
            child: const SizedBox(height: 1, width: double.infinity),
          ),
        ),
      ),
    );
  }
}

/// One day of the compact list: heading with progress and a button to add an
/// entry, then the slim rows.
class CompactDayWidget extends StatelessWidget {
  const CompactDayWidget({
    super.key,
    required this.day,
    required this.vm,
    required this.controller,
    required this.index,
    required this.addReminderCallback,
    required this.editReminderCallback,
    required this.removeReminderCallback,
    required this.toggleDoneCallback,
    required this.setDoNotAskWhenDeleteCallback,
    required this.onOpenAttachment,
    required this.colorBorders,
    required this.colorTestsInRed,
    required this.subjectThemes,
    required this.allSubjects,
    required this.showLastFetched,
  });

  final Day day;
  final DaysViewModel vm;
  final AutoScrollController controller;
  final int index;
  final AddReminderCallback addReminderCallback;
  final EditReminderCallback editReminderCallback;
  final RemoveReminderCallback removeReminderCallback;
  final ToggleDoneCallback toggleDoneCallback;
  final VoidCallback setDoNotAskWhenDeleteCallback;
  final AttachmentCallback onOpenAttachment;
  final bool colorBorders, colorTestsInRed, showLastFetched;
  final BuiltMap<String, SubjectTheme> subjectThemes;
  final BuiltList<String> allSubjects;

  void _showDeletedEntries(BuildContext context) {
    showGlassSheet<void>(
      context: context,
      builder: (context) => GlassPanel(
        title: context.t('dashboard.deletedEntries'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final homework in day.deletedHomework)
              ItemWidget(
                item: homework,
                allSubjects: allSubjects,
                isDeletedView: true,
                onOpenAttachment: onOpenAttachment,
                colorBorder: colorBorders,
                subjectThemes: subjectThemes,
                colorTestsInRed: colorTestsInRed,
                askWhenDelete: vm.askWhenDelete,
                noInternet: vm.noInternet,
              ),
          ],
        ),
      ),
    );
  }

  Widget _heading(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final progress = dayProgress(day);
    final deletedChanged = day.deletedHomework.any((h) => h.isChanged);
    final progressText = l10n.text('dashboard.progress', args: {
      'done': '${progress.done}',
      'total': '${progress.total}',
    });
    final shortProgress =
        MediaQuery.sizeOf(context).width < _shortProgressBelowWidth;
    return Padding(
      // The add button has the width of the notepad column of the rows and
      // stands right above it, its touch target fills the height of the heading.
      padding: vm.showAddReminder
          ? const EdgeInsets.fromLTRB(16, 0, DesignTokens.gutter, 0)
          : const EdgeInsets.fromLTRB(16, 8, 16, 6),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  header: true,
                  child: _DayHeadingText(
                    l10n.dashboardDayHeading(day.date),
                    key: ValueKey('day-heading-${day.date}'),
                  ),
                ),
                if (showLastFetched)
                  Text(
                    l10n.text(
                      'dashboard.syncLast',
                      args: {'time': l10n.formatTimeAgo(day.lastRequested)},
                    ),
                    style: theme.textTheme.bodySmall,
                  ),
              ],
            ),
          ),
          if (day.deletedHomework.isNotEmpty)
            AutoScrollTag(
              controller: controller,
              index: index,
              key: ValueKey(index),
              highlightColor: Colors.grey.withValues(alpha: 0.5),
              child: IconButton(
                tooltip: l10n.text('dashboard.deletedEntries'),
                visualDensity: VisualDensity.compact,
                icon: Icon(
                  Icons.delete_outline_rounded,
                  size: 20,
                  color: deletedChanged ? theme.colorScheme.error : null,
                ),
                onPressed: () => _showDeletedEntries(context),
              ),
            ),
          if (progress.total > 0)
            Text(
              shortProgress
                  ? '${progress.done}/${progress.total}'
                  : progressText,
              key: ValueKey('day-progress-${day.date}'),
              semanticsLabel: progressText,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          if (vm.showAddReminder)
            _AddEntryButton(
              key: ValueKey('day-add-entry-${day.date}'),
              onPressed: vm.noInternet
                  ? null
                  : () async {
                      final message = await showEnterReminderDialog(context);
                      if (message != null) {
                        addReminderCallback(day, message);
                      }
                    },
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    var i = index;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _heading(context),
        for (final homework in day.homework)
          CompactEntryRow(
            key: ValueKey(homework.id),
            item: homework,
            day: day,
            controller: controller,
            index: ++i,
            allSubjects: allSubjects,
            colorBorder: colorBorders,
            colorTestsInRed: colorTestsInRed,
            subjectThemes: subjectThemes,
            subjectNicks: vm.subjectNicks,
            noInternet: vm.noInternet,
            askWhenDelete: vm.askWhenDelete,
            onOpenAttachment: onOpenAttachment,
            setDone: (done) => toggleDoneCallback(homework, done),
            removeThis: () => removeReminderCallback(homework, day),
            setDoNotAskWhenDelete: setDoNotAskWhenDeleteCallback,
            editReminder: () async {
              final message = await showEnterReminderDialog(
                context,
                initialMessage: homework.subtitle.isNotEmpty
                    ? homework.subtitle
                    : homework.title,
              );
              if (message != null) {
                editReminderCallback(homework, day, message);
              }
            },
          ),
      ],
    );
  }
}

/// The "+" of a day: a small disc in a full-sized touch target.
class _AddEntryButton extends StatelessWidget {
  const _AddEntryButton({super.key, required this.onPressed});

  static const double _discSize = 30;

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return IconButton(
      tooltip: context.t('dashboard.addEntry'),
      onPressed: onPressed,
      icon: const Icon(Icons.add_rounded, size: 20),
      style: IconButton.styleFrom(
        fixedSize: const Size.square(_discSize),
        minimumSize: const Size.square(_discSize),
        padding: EdgeInsets.zero,
        // The compact density of desktops would shrink the target to 40.
        visualDensity: VisualDensity.standard,
        tapTargetSize: MaterialTapTargetSize.padded,
      ).merge(glassControlStyle(scheme, shape: const CircleBorder())),
    );
  }
}

/// How a row looks, by what it stands for.
enum CompactRowStyle { normal, test, done }

CompactRowStyle compactRowStyle(
  Homework item,
  Iterable<String> allSubjects, {
  required bool colorTestsInRed,
}) {
  if (item.checked) return CompactRowStyle.done;
  return displayedHomeworkWarning(item, allSubjects) && colorTestsInRed
      ? CompactRowStyle.test
      : CompactRowStyle.normal;
}

/// One entry in one line: subject letter, type, title and the notepad checkbox.
class CompactEntryRow extends StatelessWidget {
  const CompactEntryRow({
    super.key,
    required this.item,
    required this.day,
    required this.controller,
    required this.index,
    required this.allSubjects,
    required this.colorBorder,
    required this.colorTestsInRed,
    required this.subjectThemes,
    required this.subjectNicks,
    required this.noInternet,
    required this.askWhenDelete,
    required this.onOpenAttachment,
    required this.setDone,
    required this.removeThis,
    required this.setDoNotAskWhenDelete,
    required this.editReminder,
  });

  final Homework item;
  final Day day;
  final AutoScrollController controller;
  final int index;
  final BuiltList<String> allSubjects;
  final bool colorBorder, colorTestsInRed, noInternet, askWhenDelete;
  final BuiltMap<String, SubjectTheme> subjectThemes;

  /// The user's own subject abbreviations, see [subjectAbbreviation].
  final BuiltMap<String, String> subjectNicks;
  final AttachmentCallback onOpenAttachment;

  /// Stores the given checked state. Takes the value instead of flipping
  /// [item], so the details sheet can toggle from the entry it shows live.
  final ValueChanged<bool> setDone;
  final VoidCallback removeThis, setDoNotAskWhenDelete;
  final Future<void> Function() editReminder;

  void _toggleDone() => setDone(!item.checked);

  /// Runs [delete], after asking in a glass sheet first if the user wants to
  /// be asked, as `deleteReminderWithConfirmation` does in Legacy.
  Future<void> _delete(
    BuildContext context,
    Future<void> Function() delete,
  ) async {
    if (askWhenDelete) {
      final askAgain = await showGlassSheet<bool>(
        context: context,
        builder: (_) => const _ConfirmDeleteSheet(),
      );
      if (askAgain == null) return;
      if (!askAgain) setDoNotAskWhenDelete();
    }
    await delete();
  }

  void _openDetails(BuildContext context, Future<void> Function() delete) {
    showGlassSheet<void>(
      context: context,
      builder: (_) => EntryDetailsSheet(
        id: item.id,
        fallback: item,
        allSubjects: allSubjects,
        colorBorder: colorBorder,
        colorTestsInRed: colorTestsInRed,
        subjectThemes: subjectThemes,
        noInternet: noInternet,
        askWhenDelete: askWhenDelete,
        onOpenAttachment: onOpenAttachment,
        setDone: setDone,
        editReminder: editReminder,
        delete: () => _delete(context, delete),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final label = displayedHomeworkLabel(item, allSubjects);
    final subject = label == null ? null : l10n.translateSubjectName(label);
    final subjectShort = label == null
        ? null
        : subjectAbbreviation(label, subjectNicks, displayName: subject);
    final type = l10n.translateDashboardServerText(
        displayedHomeworkTitle(item, allSubjects));
    final title = l10n.translateDashboardServerText(
        displayedHomeworkSubtitle(item, allSubjects));
    final style =
        compactRowStyle(item, allSubjects, colorTestsInRed: colorTestsInRed);
    final subjectColor = colorBorder &&
            label != null &&
            subjectThemes.containsKey(label) &&
            style == CompactRowStyle.normal
        ? AppPalette.subjectMarker(Color(subjectThemes[label]!.color), scheme)
        : null;
    final (background, foreground, muted) = switch (style) {
      CompactRowStyle.done => (
          scheme.surfaceContainerHigh,
          scheme.onSurfaceVariant,
          scheme.onSurfaceVariant,
        ),
      CompactRowStyle.test => (scheme.exam, scheme.onExam, scheme.onExam),
      CompactRowStyle.normal => (
          scheme.surfaceContainerLowest,
          scheme.onSurface,
          scheme.onSurfaceVariant,
        ),
    };
    final border = switch (style) {
      CompactRowStyle.normal => BorderSide(
          color: subjectColor ?? scheme.outlineVariant,
          width: subjectColor == null ? 1 : 1.5,
        ),
      _ => BorderSide.none,
    };
    final target = _RowPalette(
      background: background,
      foreground: foreground,
      muted: muted,
      letter: subjectColor ?? foreground,
      accent: style == CompactRowStyle.test ? foreground : scheme.success,
      badgeBackground:
          style == CompactRowStyle.test ? scheme.onExam : scheme.primary,
      badgeForeground:
          style == CompactRowStyle.test ? scheme.exam : scheme.onPrimary,
      border: border,
    );
    final isNew = item.isNew || item.isChanged;
    final hasAttachments = item.gradeGroupSubmissions?.isNotEmpty == true;
    final canCheck = item.type != HomeworkType.grade && item.checkable;

    return AutoScrollTag(
      index: index,
      key: ValueKey(index),
      controller: controller,
      highlightColor: Colors.grey.withValues(alpha: 0.5),
      child: CommittedDeleteable(
        key: ValueKey(item.id),
        onDeleted: removeThis,
        showEntryAnimation:
            realNow.difference(item.firstSeen) < const Duration(seconds: 1),
        // Ticking an entry off fades the row between its looks instead of
        // switching colours in one frame (#114).
        builder: (context, delete) => TweenAnimationBuilder<_RowPalette>(
          tween: _RowPaletteTween(end: target),
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : compactRowStyleDuration,
          curve: compactRowStyleCurve,
          builder: (context, palette, _) => _buildRow(
            context,
            delete: delete,
            palette: palette,
            subject: subject,
            subjectShort: subjectShort,
            type: type,
            title: title,
            isNew: isNew,
            hasAttachments: hasAttachments,
            canCheck: canCheck,
          ),
        ),
      ),
    );
  }

  Widget _buildRow(
    BuildContext context, {
    required Future<void> Function() delete,
    required _RowPalette palette,
    required String? subject,
    required String? subjectShort,
    required String type,
    required String title,
    required bool isNew,
    required bool hasAttachments,
    required bool canCheck,
  }) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final foreground = palette.foreground;
    final muted = palette.muted;
    final hover = foreground.withValues(alpha: 0.1);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        DesignTokens.gutter,
        0,
        DesignTokens.gutter,
        _rowGap,
      ),
      child: GlassFocusRing(
        shape: const StadiumBorder(),
        activeTint: foreground.withValues(alpha: 0.06),
        child: Material(
          key: ValueKey('compact-row-${item.id}'),
          color: palette.background,
          shape: StadiumBorder(side: palette.border),
          // The palette tween already animates the border.
          animationDuration: Duration.zero,
          clipBehavior: Clip.antiAlias,
          // Text stands on solid colours here, so the row only gets the rim.
          child: GlassEdge(
            shape: const StadiumBorder(),
            sheen: false,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: compactRowHeight),
              child: Row(
                children: [
                  Expanded(
                    child: Semantics(
                      button: true,
                      onTap: () => _openDetails(context, delete),
                      label: [
                        if (subject != null) subject,
                        type,
                        if (title.isNotEmpty) title,
                        if (isNew)
                          l10n.text(item.isNew
                              ? 'dashboard.new'
                              : 'dashboard.changed'),
                        if (item.grade != null) item.gradeFormatted!,
                        if (canCheck)
                          l10n.text(item.checked
                              ? 'dashboard.entryDone'
                              : 'dashboard.entryOpen'),
                      ].join(', '),
                      excludeSemantics: true,
                      child: InkWell(
                        key: ValueKey('compact-row-open-${item.id}'),
                        hoverColor: Colors.transparent,
                        focusColor: Colors.transparent,
                        mouseCursor: NewDesignTheme.clickCursor,
                        onTap: () => _openDetails(context, delete),
                        child: ConstrainedBox(
                          constraints:
                              const BoxConstraints(minHeight: compactRowHeight),
                          child: Padding(
                            padding: const EdgeInsets.only(left: 14),
                            child: Row(
                              children: [
                                if (subjectShort != null)
                                  Container(
                                    key: ValueKey(
                                        'compact-row-subject-box-${item.id}'),
                                    width: 24,
                                    alignment: Alignment.center,
                                    margin: const EdgeInsets.only(right: 8),
                                    // Two letters stay on one line and shrink
                                    // to the slot at large text sizes.
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(
                                        subjectShort,
                                        key: ValueKey(
                                            'compact-row-subject-${item.id}'),
                                        maxLines: 1,
                                        softWrap: false,
                                        style: theme.textTheme.titleSmall
                                            ?.copyWith(
                                          color: palette.letter,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ),
                                Expanded(
                                  child: Text.rich(
                                    TextSpan(
                                      children: [
                                        TextSpan(
                                          text: type,
                                          style: TextStyle(
                                            fontWeight: FontWeight.w600,
                                            color: foreground,
                                          ),
                                        ),
                                        if (title.isNotEmpty)
                                          TextSpan(
                                            text: '  $title',
                                            style: TextStyle(color: muted),
                                          ),
                                      ],
                                    ),
                                    key:
                                        ValueKey('compact-row-text-${item.id}'),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.bodyMedium,
                                  ),
                                ),
                                if (hasAttachments)
                                  Padding(
                                    padding: const EdgeInsets.only(left: 6),
                                    child: Icon(
                                      Icons.attach_file_rounded,
                                      size: 16,
                                      color: muted,
                                    ),
                                  ),
                                if (isNew)
                                  Padding(
                                    padding: const EdgeInsets.only(left: 6),
                                    child: _NewBadge(
                                      text: l10n.text(item.isNew
                                          ? 'dashboard.new'
                                          : 'dashboard.changed'),
                                      background: palette.badgeBackground,
                                      foreground: palette.badgeForeground,
                                    ),
                                  ),
                                if (!canCheck) const SizedBox(width: 10),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (item.type == HomeworkType.grade)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: GradeBadge(
                        text: item.gradeFormatted!,
                        hundredths: parseBackendGradeHundredths(item.grade),
                        colorized: true,
                        style: theme.textTheme.labelLarge,
                      ),
                    )
                  else if (canCheck)
                    Tooltip(
                      message: l10n.text(item.checked
                          ? 'dashboard.markOpen'
                          : 'dashboard.markDone'),
                      child: Semantics(
                        checked: item.checked,
                        enabled: !noInternet,
                        onTap: noInternet ? null : _toggleDone,
                        label: l10n.text('dashboard.markDone'),
                        excludeSemantics: true,
                        child: InkWell(
                          key: ValueKey('compact-row-check-${item.id}'),
                          customBorder: const CircleBorder(),
                          hoverColor: hover,
                          focusColor: hover,
                          mouseCursor: NewDesignTheme.clickCursor,
                          onTap: noInternet ? null : _toggleDone,
                          child: SizedBox(
                            width: 48,
                            height: compactRowHeight,
                            child: Center(
                              child: Opacity(
                                opacity: noInternet ? 0.5 : 1,
                                child: NotepadMark(
                                  checked: item.checked,
                                  outline: foreground,
                                  accent: palette.accent,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// How long a row takes to change between its looks, in both directions.
const compactRowStyleDuration = Duration(milliseconds: 280);
const compactRowStyleCurve = Curves.easeInOut;

/// Every colour of a row that depends on its [CompactRowStyle], so that they
/// all change together with one duration and curve.
@immutable
class _RowPalette {
  const _RowPalette({
    required this.background,
    required this.foreground,
    required this.muted,
    required this.letter,
    required this.accent,
    required this.badgeBackground,
    required this.badgeForeground,
    required this.border,
  });

  final Color background,
      foreground,
      muted,
      letter,
      accent,
      badgeBackground,
      badgeForeground;
  final BorderSide border;

  (Color, Color, Color, Color, Color, Color, Color, BorderSide) get _fields => (
        background,
        foreground,
        muted,
        letter,
        accent,
        badgeBackground,
        badgeForeground,
        border,
      );

  @override
  bool operator ==(Object other) =>
      other is _RowPalette && other._fields == _fields;

  @override
  int get hashCode => _fields.hashCode;
}

class _RowPaletteTween extends Tween<_RowPalette> {
  _RowPaletteTween({super.end});

  @override
  _RowPalette lerp(double t) {
    final a = begin!, b = end!;
    return _RowPalette(
      background: Color.lerp(a.background, b.background, t)!,
      foreground: Color.lerp(a.foreground, b.foreground, t)!,
      muted: Color.lerp(a.muted, b.muted, t)!,
      letter: Color.lerp(a.letter, b.letter, t)!,
      accent: Color.lerp(a.accent, b.accent, t)!,
      badgeBackground: Color.lerp(a.badgeBackground, b.badgeBackground, t)!,
      badgeForeground: Color.lerp(a.badgeForeground, b.badgeForeground, t)!,
      border: BorderSide.lerp(a.border, b.border, t),
    );
  }
}

class _NewBadge extends StatelessWidget {
  const _NewBadge({
    required this.text,
    required this.background,
    required this.foreground,
  });

  final String text;
  final Color background, foreground;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: background,
        shape: const StadiumBorder(),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
        child: Text(
          text,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: foreground,
              ),
        ),
      ),
    );
  }
}

/// Everything a row has no room for: the full text, its history, attachments
/// and the actions on the entry. Follows the entry while the sheet is open.
class EntryDetailsSheet extends StatelessWidget {
  const EntryDetailsSheet({
    super.key,
    required this.id,
    required this.fallback,
    required this.allSubjects,
    required this.colorBorder,
    required this.colorTestsInRed,
    required this.subjectThemes,
    required this.noInternet,
    required this.askWhenDelete,
    required this.onOpenAttachment,
    required this.setDone,
    required this.editReminder,
    required this.delete,
  });

  final int id;
  final Homework fallback;
  final BuiltList<String> allSubjects;
  final bool colorBorder, colorTestsInRed, noInternet, askWhenDelete;
  final BuiltMap<String, SubjectTheme> subjectThemes;
  final AttachmentCallback onOpenAttachment;
  final ValueChanged<bool> setDone;
  final Future<void> Function() editReminder, delete;

  @override
  Widget build(BuildContext context) =>
      StoreConnection<AppState, AppActions, Homework?>(
        connect: (state) => (state.dashboardState.allDays ?? const <Day>[])
            .expand((day) => day.homework)
            .firstWhereOrNull((homework) => homework.id == id),
        builder: (context, current, actions) =>
            _buildSheet(context, current ?? fallback),
      );

  Widget _buildSheet(BuildContext context, Homework item) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final label = displayedHomeworkLabel(item, allSubjects);
    final type = l10n.translateDashboardServerText(
        displayedHomeworkTitle(item, allSubjects));
    final title = l10n.translateDashboardServerText(
        displayedHomeworkSubtitle(item, allSubjects));
    final selfCreated = isLocalReminderAssessmentHomework(item, allSubjects);
    final canEdit = item.type == HomeworkType.homework && item.deleteable;
    final canCheck = item.type != HomeworkType.grade && item.checkable;
    final navigator = Navigator.of(context);
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (label != null)
              Text(
                l10n.translateSubjectName(label),
                style: theme.textTheme.labelLarge?.copyWith(
                  color: scheme.primary,
                ),
              ),
            Text(type, style: theme.textTheme.titleLarge),
            if (title.isNotEmpty) ...[
              const SizedBox(height: 6),
              LinkifiedText(title, style: theme.textTheme.bodyLarge),
            ],
            if (item.type == HomeworkType.grade) ...[
              const SizedBox(height: 8),
              GradeBadge(
                text: item.gradeFormatted!,
                hundredths: parseBackendGradeHundredths(item.grade),
                colorized: true,
                style: theme.textTheme.titleMedium,
              ),
            ],
            if (!selfCreated && label != null) ...[
              const SizedBox(height: 10),
              Text(
                formatChanged(l10n, item),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
            if (item.previousVersion != null)
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: Text(l10n.text('dashboard.versions')),
                children: [
                  ItemWidget(
                    item: item,
                    allSubjects: allSubjects,
                    isHistory: true,
                    onOpenAttachment: onOpenAttachment,
                    colorBorder: colorBorder,
                    subjectThemes: subjectThemes,
                    colorTestsInRed: colorTestsInRed,
                    askWhenDelete: askWhenDelete,
                    noInternet: noInternet,
                  ),
                ],
              ),
            if (item.gradeGroupSubmissions?.isNotEmpty == true) ...[
              const SizedBox(height: 8),
              Text(l10n.text('ui.attachment'),
                  style: theme.textTheme.titleMedium),
              for (final attachment in item.gradeGroupSubmissions!)
                AttachmentWidget(
                  ggs: attachment,
                  noInternet: noInternet,
                  openCallback: onOpenAttachment,
                ),
            ],
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (canCheck)
                  FilledButton.tonalIcon(
                    key: const Key('entry-details-toggle'),
                    // Flips the live entry, not the one the sheet opened
                    // with, so pressing again undoes the press (#112).
                    onPressed: noInternet ? null : () => setDone(!item.checked),
                    icon: NotepadMark(
                      checked: item.checked,
                      size: 20,
                      outline: scheme.onSecondaryContainer,
                    ),
                    label: Text(l10n.text(item.checked
                        ? 'dashboard.markOpen'
                        : 'dashboard.markDone')),
                  ),
                if (canEdit)
                  OutlinedButton.icon(
                    key: const Key('entry-details-edit'),
                    onPressed: noInternet
                        ? null
                        : () {
                            navigator.pop();
                            editReminder();
                          },
                    icon: const Icon(Icons.edit_outlined),
                    label: Text(l10n.text('dashboard.editEntry')),
                  ),
                if (item.deleteable)
                  OutlinedButton.icon(
                    key: const Key('entry-details-delete'),
                    onPressed: noInternet
                        ? null
                        : () {
                            navigator.pop();
                            delete();
                          },
                    icon: const Icon(Icons.delete_outline_rounded),
                    label: Text(l10n.text('button.delete')),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Asks whether to delete a reminder, with the choice never to be asked
/// again. Pops whether to ask again next time, or null for "no".
class _ConfirmDeleteSheet extends StatefulWidget {
  const _ConfirmDeleteSheet();

  @override
  State<_ConfirmDeleteSheet> createState() => _ConfirmDeleteSheetState();
}

class _ConfirmDeleteSheetState extends State<_ConfirmDeleteSheet> {
  var _ask = true;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return GlassPanel(
      title: l10n.text('dashboard.reminder.deleteQuestion'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SwitchListTile.adaptive(
            key: const Key('reminder-delete-never-ask'),
            contentPadding: EdgeInsets.zero,
            title: Text(l10n.text('dashboard.neverAsk')),
            value: !_ask,
            onChanged: (value) => setState(() => _ask = !value),
          ),
          const SizedBox(height: 12),
          SettingsSheetActions(
            children: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(l10n.text('common.cancel')),
              ),
              FilledButton(
                key: const Key('reminder-delete-confirm'),
                onPressed: () => Navigator.pop(context, _ask),
                child: Text(l10n.text('button.delete')),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
