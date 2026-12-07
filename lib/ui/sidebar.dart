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

import 'package:collapsible_sidebar/collapsible_sidebar.dart';
import 'package:dr/i18n/app_localizations.dart';
import 'package:dr/main.dart';
import 'package:dr/middleware/middleware.dart';
import 'package:dr/ui/app_popup_button.dart';
import 'package:dr/ui/profile_avatar.dart';
import 'package:flutter/material.dart';

typedef SelectAccountCallback = void Function(int index);

class Sidebar extends StatelessWidget {
  const Sidebar({
    super.key,
    required this.drawerExpanded,
    required this.onDrawerExpansionChange,
    required this.username,
    required this.userIcon,
    required this.tabletMode,
    required this.goHome,
    required this.currentSelected,
    required this.showGrades,
    required this.showAbsences,
    required this.showCalendar,
    required this.showExamCalendar,
    required this.showClassRegister,
    required this.showCourseMaterials,
    required this.showHomeworkSummary,
    this.showTeachino,
    required this.showCertificate,
    required this.showMessages,
    required this.showProfile,
    required this.showSettings,
    required this.logout,
    required this.otherAccounts,
    required this.selectAccount,
    required this.addAccount,
    required this.removeCurrentAccount,
    required this.passwordSavingEnabled,
  });

  final DrawerCallback onDrawerExpansionChange;
  final VoidCallback goHome,
      showGrades,
      showAbsences,
      showCalendar,
      showExamCalendar,
      showClassRegister,
      showCourseMaterials,
      showHomeworkSummary,
      showCertificate,
      showMessages,
      showProfile,
      showSettings,
      logout,
      addAccount,
      removeCurrentAccount;

  /// Opens Teachino; null hides the entry, as for a school without it.
  final VoidCallback? showTeachino;
  final bool tabletMode, drawerExpanded, passwordSavingEnabled;
  final Pages currentSelected;
  final String? username, userIcon;
  final List<String> otherAccounts;
  final SelectAccountCallback selectAccount;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final showExpandedHeader = !tabletMode || drawerExpanded;
    final accountEntries = <AppPopupButtonEntry<int>>[
      AppPopupButtonEntry<int>(
        value: 0,
        label: username ?? "?",
        leading: const Icon(Icons.person_outline_rounded, size: 20),
      ),
      for (var index = 0; index < otherAccounts.length; index++)
        AppPopupButtonEntry<int>(
          value: index + 1,
          label: otherAccounts[index],
          leading: const Icon(Icons.switch_account_rounded, size: 20),
        ),
      AppPopupButtonEntry<int>(
        value: otherAccounts.length + 1,
        label: l10n.text('sidebar.addAccount'),
        leading: const Icon(Icons.person_add_alt_1, size: 20),
      ),
    ];

    return CollapsibleSidebar(
      onExpansionChange: onDrawerExpansionChange,
      alwaysExpanded: !tabletMode,
      expanded: drawerExpanded,
      iconSize: 26,
      textStyle: theme.textTheme.titleMedium?.copyWith(fontSize: 15),
      fitItemsToBottom: true,
      borderRadius: 0,
      // 62 - 20 px container padding leaves a square 42 px item.
      minWidth: 62,
      screenPadding: 0,
      title: showExpandedHeader
          ? Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: AppPopupButton<int>(
                selectedValue: 0,
                expand: true,
                // 40 px tall, the room the drawer gives its header at the
                // normal text size (#148).
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                borderRadius: const BorderRadius.all(Radius.circular(16)),
                entries: accountEntries,
                labelBuilder: (_) => username ?? "?",
                onLongPress: () => _confirmRemoveCurrentAccount(context),
                onSelected: (value) {
                  scaffoldKey?.currentState?.closeDrawerIfOpen();
                  if (value == otherAccounts.length + 1) {
                    addAccount();
                  } else if (value != 0) {
                    selectAccount(value - 1);
                  }
                },
              ),
            )
          : const SizedBox.shrink(),
      titleTooltip: showExpandedHeader ? username ?? "?" : "",
      toggleTooltipCollapsed: l10n.text('sidebar.expand'),
      toggleTooltipExpanded: l10n.text('sidebar.collapse'),
      toggleTitle: const SizedBox(),
      backgroundColor: scheme.surface,
      avatar: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          scaffoldKey?.currentState?.closeDrawerIfOpen();
          showProfile();
        },
        child: ProfileAvatar(
          imageUrl: userIcon,
          size: 56,
        ),
      ),
      unselectedIconColor: theme.iconTheme.color!,
      selectedIconColor: scheme.primary,
      unselectedTextColor: theme.textTheme.titleMedium!.color!,
      selectedTextColor: scheme.primary,
      selectedIconBox: scheme.primary.withValues(alpha: 0.12),
      items: [
        if (tabletMode)
          CollapsibleItem(
            isSelected: currentSelected == Pages.homework,
            icon: Icons.dashboard_outlined,
            text: l10n.text('sidebar.dashboard'),
            onPressed: goHome,
          ),
        CollapsibleItem(
          builder: (child) => child,
          onPressed: showGrades,
          isSelected: currentSelected == Pages.grades,
          text: l10n.text('sidebar.grades'),
          icon: Icons.auto_graph_outlined,
        ),
        CollapsibleItem(
            text: l10n.text('sidebar.absences'),
            icon: Icons.event_busy_outlined,
            isSelected: currentSelected == Pages.absences,
            onPressed: showAbsences),
        CollapsibleItem(
          text: l10n.text('sidebar.calendar'),
          icon: Icons.calendar_month_outlined,
          isSelected: currentSelected == Pages.calendar,
          onPressed: showCalendar,
        ),
        CollapsibleItem(
          text: l10n.text('sidebar.examCalendar'),
          icon: Icons.school_outlined,
          isSelected: currentSelected == Pages.examCalendar,
          onPressed: showExamCalendar,
        ),
        CollapsibleItem(
          text: l10n.text('sidebar.classRegister'),
          icon: Icons.fact_check_outlined,
          isSelected: currentSelected == Pages.classRegister,
          onPressed: showClassRegister,
        ),
        CollapsibleItem(
          text: l10n.text('sidebar.courseMaterials'),
          icon: Icons.folder_copy_outlined,
          isSelected: currentSelected == Pages.courseMaterials,
          onPressed: showCourseMaterials,
        ),
        if (showTeachino case final showTeachino?)
          CollapsibleItem(
            text: l10n.text('teachino.title'),
            // The exam calendar already has the school icon here.
            icon: Icons.cast_for_education_outlined,
            isSelected: currentSelected == Pages.teachino,
            onPressed: showTeachino,
          ),
        CollapsibleItem(
          text: l10n.text('sidebar.homework'),
          icon: Icons.assignment_outlined,
          isSelected: currentSelected == Pages.homeworkSummary,
          onPressed: showHomeworkSummary,
        ),
        CollapsibleItem(
          text: l10n.text('sidebar.certificate'),
          icon: Icons.description_outlined,
          isSelected: currentSelected == Pages.certificate,
          onPressed: showCertificate,
        ),
        CollapsibleItem(
          text: l10n.text('sidebar.messages'),
          icon: Icons.mark_email_unread_outlined,
          isSelected: currentSelected == Pages.messages,
          onPressed: showMessages,
        ),
        CollapsibleItem(
          hasDivider: true,
          text: l10n.text('sidebar.settings'),
          icon: Icons.tune,
          isSelected: currentSelected == Pages.settings,
          builder: (child) => child,
          onPressed: showSettings,
        ),
        CollapsibleItem(
          hasDivider: true,
          text: l10n.text('sidebar.logout'),
          icon: Icons.logout_rounded,
          onPressed: logout,
        ),
      ],
      body: const SizedBox(),
    );
  }

  Future<void> _confirmRemoveCurrentAccount(BuildContext context) async {
    if (await confirmRemoveAccount(context, username)) {
      removeCurrentAccount();
    }
  }
}

/// Asks whether the account of [username] should be removed from this device.
Future<bool> confirmRemoveAccount(
  BuildContext context,
  String? username,
) async {
  final l10n = context.l10n;
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(l10n.text('login.removeAccount.title')),
      content: Text(
        l10n.text('login.removeAccount.body',
            args: {'account': username ?? '?'}),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: Text(l10n.text('common.cancel')),
        ),
        // Destructive, unlike signing out, which keeps the account.
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: Theme.of(dialogContext).colorScheme.error,
            foregroundColor: Theme.of(dialogContext).colorScheme.onError,
          ),
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: Text(l10n.text('login.removeAccount')),
        ),
      ],
    ),
  );
  return confirmed == true;
}
