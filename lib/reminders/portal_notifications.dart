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
import 'dart:io';

import 'package:dbus/dbus.dart';
import 'package:dr/host_platform.dart';

/// Shows desktop notifications through the XDG desktop portal.
///
/// Inside the Flatpak the app has no access to the notification daemon
/// (`org.freedesktop.Notifications`); Flathub only allows the portal, which
/// needs no permission.
abstract interface class PortalNotifications {
  /// Starts listening for taps; [onTap] receives the payload of the
  /// notification the user activated.
  Future<void> initialize(void Function(String? payload) onTap);

  Future<void> show({
    required int id,
    required String title,
    required String body,
    String? payload,
  });
}

/// The portal on Linux when the app runs in a Flatpak sandbox, otherwise
/// null (the notification plugin talks to the daemon directly there).
PortalNotifications? portalNotificationsForPlatform() =>
    HostPlatform.isLinux && File('/.flatpak-info').existsSync()
        ? DBusPortalNotifications()
        : null;

/// `org.freedesktop.portal.Notification` on the session bus.
class DBusPortalNotifications implements PortalNotifications {
  DBusPortalNotifications({DBusClient? client}) : _client = client;

  static const _interface = 'org.freedesktop.portal.Notification';
  static const _defaultAction = 'open';

  DBusClient? _client;
  StreamSubscription<DBusSignal>? _taps;

  /// Payloads of the notifications shown in this run, by portal id. Taps
  /// arrive only while the app runs, which is the only time it shows any.
  final _payloads = <String, String?>{};

  DBusRemoteObject get _portal => DBusRemoteObject(
        _client ??= DBusClient.session(),
        name: 'org.freedesktop.portal.Desktop',
        path: DBusObjectPath('/org/freedesktop/portal/desktop'),
      );

  static String _portalId(int id) => 'reminder-$id';

  @override
  Future<void> initialize(void Function(String? payload) onTap) async {
    await _taps?.cancel();
    // A sandboxed app that is not D-Bus activatable receives its actions
    // through this signal.
    _taps = DBusRemoteObjectSignalStream(
      object: _portal,
      interface: _interface,
      name: 'ActionInvoked',
      signature: DBusSignature('ssav'),
    ).listen((signal) {
      final id = signal.values[0].asString();
      if (!_payloads.containsKey(id)) return;
      onTap(_payloads[id]);
    });
  }

  @override
  Future<void> show({
    required int id,
    required String title,
    required String body,
    String? payload,
  }) async {
    final portalId = _portalId(id);
    _payloads[portalId] = payload;
    await _portal.callMethod(
      _interface,
      'AddNotification',
      [
        DBusString(portalId),
        DBusDict.stringVariant({
          'title': DBusString(title),
          'body': DBusString(body),
          'priority': const DBusString('high'),
          'default-action': const DBusString(_defaultAction),
        }),
      ],
      replySignature: DBusSignature.empty,
    );
  }
}
