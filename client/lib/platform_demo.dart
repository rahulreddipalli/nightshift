import 'models.dart';

bool get supportsLiveHost => false;
bool get isDesktopClient => false;

class Storage {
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
Future<void> launchStream(HostSettings s, Library lib, Game game) async =>
    throw UnsupportedError('Demo only');
Future<void> openStreamingClient(HostSettings s) async => throw UnsupportedError('Demo only');

Future<bool> hasEmbeddedStreaming() async => false;
Future<void> manageStreamingHosts() async => throw UnsupportedError('Demo only');
