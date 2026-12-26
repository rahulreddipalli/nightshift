import 'dart:async';

import 'models.dart';

bool get supportsLiveHost => false;
bool get isDesktopClient => false;

class Storage {
  Future<String?> selectedOrigin() async => null;
  Future<void> saveSelectedOrigin(String? uuid) async {}
  Future<Library?> readOriginCache(String uuid) async => null;
  Future<void> writeOriginCache(String uuid, Map<String,dynamic> data) async {}
  Future<void> clearOriginCache(String uuid) async {}

  Future<Map<String,List<String>>> readPreferences() async => {};
  Future<void> savePreferences(Map<String,List<String>> prefs) async {}
  Future<HostSettings> settings() async => const HostSettings();
  Future<void> saveSettings(HostSettings s) async => throw UnsupportedError('Demo only');
  Future<Library?> readCache(HostSettings s) async => null;
  Future<void> writeCache(HostSettings s, Map<String, dynamic> data) async {}
}
class HostApi {
  final HostSettings settings;
  HostApi(this.settings);
  Future<Map<String, dynamic>> get(String path) async => throw UnsupportedError('Demo only');
}
Future<void> wake(HostSettings s) async => throw UnsupportedError('Demo only');
Future<bool> launchStream(HostSettings s, Library lib, Game game, {String? artworkPath, bool reduceMotion = false, bool cinematicLaunch = false, (int, int)? resolution}) async =>
    throw UnsupportedError('Demo only');
Future<void> openStreamingClient(HostSettings s) async => throw UnsupportedError('Demo only');

Future<bool> hasEmbeddedStreaming() async => false;
Future<void> startOriginDiscovery() async {}
Future<void> stopOriginDiscovery() async {}
Future<OriginSnapshot> originSnapshot() async => const OriginSnapshot();
Future<String> originPin() async => throw UnsupportedError('Demo only');
Future<OriginHost> pairOrigin(String uuid, String pin) async => throw UnsupportedError('Demo only');
Future<void> cancelOriginPair() async {}
Future<OriginHost> addOrigin(String address) async => throw UnsupportedError('Demo only');
Future<void> wakeSavedOrigin(String uuid) async => throw UnsupportedError('Demo only');
Future<void> forgetOrigin(String uuid) async => throw UnsupportedError('Demo only');
Future<Map<String,dynamic>> nativeLibrary(String uuid) async => throw UnsupportedError('Demo only');

Future<List<Map<String,dynamic>>> streamSettingsSnapshot({String? profile}) async => [];
Future<List<Map<String,dynamic>>> changeStreamSetting(String key, Object value, {String? profile}) async => [];
Future<List<Map<String,dynamic>>> invokeStreamSetting(String key) async => [];

Future<List<Map<String,dynamic>>> resetStreamProfile(String profile) async => [];

Future<Map<String, Object?>> streamLaunchQuality(String profile) async =>
    throw UnsupportedError('Stream quality is unavailable');

Stream<NativeOriginSession?> watchNativeOriginSession() => const Stream.empty();
Future<bool> resumeNativeOriginSession(NativeOriginSession session) async => false;
