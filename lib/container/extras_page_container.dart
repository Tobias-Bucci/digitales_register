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

import 'package:dr/actions/app_actions.dart';
import 'package:dr/app_state.dart';
import 'package:dr/container/sidebar_container.dart';
import 'package:dr/main.dart';
import 'package:dr/middleware/middleware.dart';
import 'package:dr/ui/extras_page.dart';
import 'package:dr/ui/teachino/teachino_pages.dart';
import 'package:flutter/material.dart';
import 'package:flutter_built_redux/flutter_built_redux.dart';

class ExtrasPageContainer extends StatelessWidget {
  const ExtrasPageContainer({super.key});

  @override
  Widget build(BuildContext context) =>
      StoreConnection<AppState, AppActions, String?>(
        // Only the Teachino entry depends on the account: its school's link.
        connect: (state) =>
            teachinoSupported ? state.config?.teachinoLaunchUrl : null,
        builder: (context, teachinoLaunchUrl, actions) => ExtrasPage(
          showClassRegister: showClassRegisterPage,
          showHomeworkSummary: showHomeworkSummaryPage,
          showCertificate: actions.routingActions.showCertificate.call,
          showAbsences: actions.routingActions.showAbsences.call,
          showCourseMaterials: showCourseMaterialsPage,
          showTeachino: teachinoLaunchUrl == null
              ? null
              : () => showTeachinoPage(teachinoLaunchUrl),
        ),
      );
}

/// Opens the Teachino courses of the account, below Extras.
void showTeachinoPage(String launchUrl) {
  scaffoldKey!.currentState!.selectContentWidget(
    TeachinoCoursesPage(
      key: UniqueKey(),
      dataSource: teachinoDataSource(launchUrl: launchUrl),
    ),
    Pages.teachino,
  );
}
