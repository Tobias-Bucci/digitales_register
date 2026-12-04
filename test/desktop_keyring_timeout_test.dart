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

import 'package:dr/desktop.dart';
import 'package:dr/host_platform.dart';
import 'package:flutter_test/flutter_test.dart';

/// A keyring whose calls never complete, like a Secret portal that waits for
/// an unlock prompt that never appears (#186).
class _SilentKeyring implements DatabaseKeyring {
  @override
  Future<String?> read() => Completer<String?>().future;

  @override
  Future<void> write(String key) => Completer<void>().future;
}

/// A keyring that has no entry yet and never answers the write.
class _EmptyKeyringSilentOnWrite implements DatabaseKeyring {
  @override
  Future<String?> read() async => null;

  @override
  Future<void> write(String key) => Completer<void>().future;
}

class _WorkingKeyring implements DatabaseKeyring {
  _WorkingKeyring(this.stored);

  String? stored;

  @override
  Future<String?> read() async => stored;

  @override
  Future<void> write(String key) async => stored = key;
}

void main() {
  const timeout = Duration(milliseconds: 50);
  late Directory home;
  late File keyFile;
  final previousPlatform = HostPlatform.debugOverride;

  setUp(() async {
    HostPlatform.debugOverride = HostOperatingSystem.linux;
    DesktopSecureStorage.keyringFallbackNotice.value = false;
    home = await Directory.systemTemp.createTemp('dr_keyring_timeout');
    keyFile = File('${home.path}/database.key');
  });

  tearDown(() async {
    HostPlatform.debugOverride = previousPlatform;
    DesktopSecureStorage.keyringFallbackNotice.value = false;
    await home.delete(recursive: true);
  });

  test('a silent keyring on a fresh install falls back to a key file',
      () async {
    final key = await DesktopSecureStorage.readDatabaseKey(home, keyFile,
        keyring: _SilentKeyring(), timeout: timeout);

    expect(key, isNotNull);
    expect(await keyFile.readAsString(), key);
    expect(DesktopSecureStorage.keyringFallbackNotice.value, isTrue);
  });

  test('a silent keyring never replaces the key of an existing database',
      () async {
    await File('${home.path}/database.hive').writeAsBytes([1, 2, 3]);

    final key = await DesktopSecureStorage.readDatabaseKey(home, keyFile,
        keyring: _SilentKeyring(), timeout: timeout);

    // Null keeps this session in memory (the caller shows the notice); the
    // database stays untouched.
    expect(key, isNull);
    expect(await keyFile.exists(), isFalse);
  });

  test('a keyring that never stores the new key keeps it in a key file',
      () async {
    final key = await DesktopSecureStorage.readDatabaseKey(home, keyFile,
        keyring: _EmptyKeyringSilentOnWrite(), timeout: timeout);

    expect(key, isNotNull);
    expect(await keyFile.readAsString(), key);
  });

  test('a working keyring keeps the key and needs no key file', () async {
    final keyring = _WorkingKeyring('stored-key');

    final key = await DesktopSecureStorage.readDatabaseKey(home, keyFile,
        keyring: keyring, timeout: timeout);

    expect(key, 'stored-key');
    expect(await keyFile.exists(), isFalse);
    expect(DesktopSecureStorage.keyringFallbackNotice.value, isFalse);
  });

  test('a working keyring without an entry stores a new key', () async {
    final keyring = _WorkingKeyring(null);

    final key = await DesktopSecureStorage.readDatabaseKey(home, keyFile,
        keyring: keyring, timeout: timeout);

    expect(key, isNotNull);
    expect(keyring.stored, key);
    expect(await keyFile.exists(), isFalse);
  });
}
