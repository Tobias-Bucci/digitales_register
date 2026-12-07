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
import 'package:dr/actions/app_actions.dart';
import 'package:dr/actions/login_actions.dart';
import 'package:dr/app_state.dart';
import 'package:dr/container/exam_calendar_container.dart';
import 'package:dr/container/extras_page_container.dart';
import 'package:dr/diagnostics_service.dart';
import 'package:dr/main.dart';
import 'package:dr/middleware/middleware.dart';
import 'package:dr/profile_picture.dart';
import 'package:dr/ui/class_register_page.dart';
import 'package:dr/ui/course_materials_page.dart';
import 'package:dr/ui/homework_summary_page.dart';
import 'package:dr/ui/sidebar.dart';
import 'package:flutter/material.dart' hide Builder;
import 'package:flutter_built_redux/flutter_built_redux.dart';

part 'sidebar_container.g.dart';

void showExamCalendarPage() {
  scaffoldKey!.currentState!.selectContentWidget(
    const ExamCalendarContainer(),
    Pages.examCalendar,
  );
}

void showClassRegisterPage() {
  scaffoldKey!.currentState!.selectContentWidget(
    ClassRegisterPage(key: UniqueKey()),
    Pages.classRegister,
  );
}

void showCourseMaterialsPage() {
  scaffoldKey!.currentState!.selectContentWidget(
    CourseMaterialsPage(key: UniqueKey()),
    Pages.courseMaterials,
  );
}

void showHomeworkSummaryPage() {
  scaffoldKey!.currentState!.selectContentWidget(
    const HomeworkSummaryPage(),
    Pages.homeworkSummary,
  );
}

class SidebarContainer extends StatelessWidget {
  final bool tabletMode;
  final VoidCallback goHome;
  final Pages currentSelected;

  const SidebarContainer(
      {super.key,
      required this.tabletMode,
      required this.goHome,
      required this.currentSelected});
  @override
  Widget build(BuildContext context) {
    return StoreConnection<AppState, AppActions, SidebarViewModel>(
      builder: (BuildContext context, state, AppActions actions) {
        diagnostics.screen(currentSelected.name);
        return Sidebar(
          currentSelected: currentSelected,
          drawerExpanded: state.drawerInitiallyFullyExpanded,
          goHome: goHome,
          onDrawerExpansionChange:
              actions.settingsActions.drawerExpandedChange.call,
          tabletMode: tabletMode,
          userIcon: state.userIcon,
          username: state.username,
          showAbsences: actions.routingActions.showAbsences.call,
          showCalendar: actions.routingActions.showCalendar.call,
          showExamCalendar: showExamCalendarPage,
          showClassRegister: showClassRegisterPage,
          showCourseMaterials: showCourseMaterialsPage,
          showHomeworkSummary: showHomeworkSummaryPage,
          showTeachino: state.teachinoLaunchUrl == null
              ? null
              : () => showTeachinoPage(state.teachinoLaunchUrl!),
          showCertificate: actions.routingActions.showCertificate.call,
          showGrades: actions.routingActions.showGrades.call,
          showMessages: actions.routingActions.showMessages.call,
          showProfile: actions.routingActions.showProfile.call,
          showSettings: actions.routingActions.showSettings.call,
          otherAccounts: state.otherAccounts.toList(),
          selectAccount: actions.loginActions.selectAccount.call,
          addAccount: actions.loginActions.addAccount.call,
          removeCurrentAccount: actions.loginActions.removeCurrentAccount.call,
          logout: () => actions.loginActions.logout(
            LogoutPayload(
              (b) => b
                ..hard = true
                ..forced = false,
            ),
          ),
          passwordSavingEnabled: state.passwordSavingEnabled,
        );
      },
      connect: (AppState state) {
        return SidebarViewModel(
          (b) => b
            ..username = state.config?.fullName ?? state.loginState.username
            ..userIcon = buildProfilePictureUrl(
              baseUrl: state.url,
              picture: state.profileState.picture,
            )
            ..drawerInitiallyFullyExpanded =
                state.settingsState.drawerFullyExpanded
            ..otherAccounts = state.loginState.otherAccounts.toBuilder()
            ..passwordSavingEnabled = !state.settingsState.noPasswordSaving
            ..teachinoLaunchUrl =
                teachinoSupported ? state.config?.teachinoLaunchUrl : null,
        );
      },
    );
  }
}

abstract class SidebarViewModel
    implements Built<SidebarViewModel, SidebarViewModelBuilder> {
  String? get username;

  String? get userIcon;
  bool get drawerInitiallyFullyExpanded;
  bool get passwordSavingEnabled;
  BuiltList<String> get otherAccounts;

  /// The link that opens Teachino for the school; null hides its entry.
  String? get teachinoLaunchUrl;

  factory SidebarViewModel([void Function(SidebarViewModelBuilder)? updates]) =
      _$SidebarViewModel;
  SidebarViewModel._();
}
