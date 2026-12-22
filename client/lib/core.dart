import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class Game {
  final String id, name;
  final String? uuid, cover;
  const Game(this.id, this.name, this.uuid, this.cover);
  factory Game.fromJson(Map<String, dynamic> j) =>
      Game(j['id'] as String, j['name'] as String, j['app_uuid'] as String?,
          j['cover'] as String?);
  Uint8List? get art {
    try {
      return cover == null ? null : base64Decode(cover!);
    } on FormatException {
      return null;
    }
  }
}

class Library {
  final String hostName, hostUuid, hostAddress;
  final List<Game> games;
  Library.fromJson(Map<String, dynamic> j)
      : hostName = j['host_name'] as String,
        hostUuid = j['host_uuid'] as String,
        hostAddress = j['host_address'] as String,
        games = (j['games'] as List)
            .map((v) => Game.fromJson(Map<String, dynamic>.from(v as Map)))
            .toList();
}

class HostSettings {
  final String url, token, fingerprint, mac, broadcast, desktopExe;
  const HostSettings({
    this.url = '', this.token = '', this.fingerprint = '',
    this.mac = '', this.broadcast = '255.255.255.255',
    this.desktopExe = r'C:\Program Files\Moonlight Game Streaming\Moonlight.exe',
  });

  factory HostSettings.fromJson(Map<String, dynamic> j) => HostSettings(
    url: j['url'] ?? '', token: j['token'] ?? '',
    fingerprint: j['fingerprint'] ?? '', mac: j['mac'] ?? '',
    broadcast: j['broadcast'] ?? '255.255.255.255',
    desktopExe: j['desktopExe'] ??
        r'C:\Program Files\Moonlight Game Streaming\Moonlight.exe',
  );
  Map<String, String> toJson() => {
    'url': url, 'token': token, 'fingerprint': fingerprint,
    'mac': mac, 'broadcast': broadcast, 'desktopExe': desktopExe,
  };
  String get pin => fingerprint.replaceAll(':', '').toLowerCase().trim();
  String get cacheKey => sha256.convert(utf8.encode('$url|$pin')).toString();
  bool get configured => url.isNotEmpty && token.isNotEmpty && pin.length == 64;
  void validate() {
    final uri = Uri.parse(url);
    if (uri.scheme != 'https' || uri.host.isEmpty || uri.userInfo.isNotEmpty ||
        uri.query.isNotEmpty || uri.fragment.isNotEmpty ||
        (uri.path.isNotEmpty && uri.path != '/')) {
      throw const FormatException('Enter an HTTPS host URL, e.g. https://192.168.1.50:8765');
    }
    if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(pin)) {
      throw const FormatException('Enter the 64-character certificate fingerprint.');
    }
    if (token.length < 32) throw const FormatException('Enter the host access token.');
    magicPacket(mac);
    if (InternetAddress.tryParse(broadcast)?.type != InternetAddressType.IPv4) {
      throw const FormatException('Enter a valid IPv4 broadcast address.');
    }
  }
}

Uint8List magicPacket(String mac) {
  final compact = mac.replaceAll(RegExp(r'[:-]'), '');
  if (!RegExp(r'^[0-9a-fA-F]{12}$').hasMatch(compact)) {
    throw const FormatException('Enter the Ethernet MAC as six hexadecimal pairs.');
  }
  final bytes = List.generate(6, (i) =>
      int.parse(compact.substring(i * 2, i * 2 + 2), radix: 16));
  return Uint8List.fromList([
    ...List.filled(6, 255), for (int i = 0; i < 16; i++) ...bytes
  ]);
}

Future<void> wake(HostSettings settings) async {
  final socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
  try {
    socket.broadcastEnabled = true;
    final packet = magicPacket(settings.mac);
    for (var i = 0; i < 3; i++) {
      socket.send(packet, InternetAddress(settings.broadcast), 9);
      await Future<void>.delayed(const Duration(milliseconds: 120));
    }
  } finally {
    socket.close();
  }
}

class Storage {
  final FlutterSecureStorage _secure = const FlutterSecureStorage();
  Future<HostSettings> settings() async {
    final s = await _secure.read(key: 'host-v1');
    return s == null ? const HostSettings() :
      HostSettings.fromJson(Map<String, dynamic>.from(jsonDecode(s) as Map));
  }
  Future<void> saveSettings(HostSettings s) =>
      _secure.write(key: 'host-v1', value: jsonEncode(s.toJson()));
  Future<File> _cache(HostSettings s) async {
    final dir = await getApplicationSupportDirectory();
    await dir.create(recursive: true);
    return File('${dir.path}/library-${s.cacheKey}.json');
  }
  Future<Library?> readCache(HostSettings s) async {
    try {
      final f = await _cache(s);
      return Library.fromJson(Map<String, dynamic>.from(jsonDecode(await f.readAsString()) as Map));
    } catch (_) {
      return null;
    }
  }
  Future<void> writeCache(HostSettings s, Map<String, dynamic> data) async {
    final f = await _cache(s);
    final temp = File('${f.path}.tmp');
    await temp.writeAsString(jsonEncode(data), flush: true);
    await temp.rename(f.path);
  }
}

class HostApi {
  final HostSettings settings;
  HostApi(this.settings);
  Future<Map<String, dynamic>> get(String path) async {
    // Empty trust store: the locally copied SHA-256 certificate is the trust anchor.
    final client = HttpClient(context: SecurityContext(withTrustedRoots: false));
    client.connectionTimeout = const Duration(seconds: 4);
    client.badCertificateCallback = (cert, host, port) =>
        sha256.convert(cert.der).toString() == settings.pin &&
        DateTime.now().isBefore(cert.endValidity) &&
        DateTime.now().isAfter(cert.startValidity);
    try {
      final request = await client.getUrl(Uri.parse(settings.url).resolve(path))
          .timeout(const Duration(seconds: 5));
      request.followRedirects = false;
      request.headers.set('Authorization', 'Bearer ${settings.token}');
      final response = await request.close().timeout(const Duration(seconds: 8));
      if (response.statusCode != 200) {
        throw HttpException('Host returned HTTP ${response.statusCode}');
      }
      final bytes = BytesBuilder(copy: false);
      await for (final chunk in response.timeout(const Duration(seconds: 10))) {
        bytes.add(chunk);
        if (bytes.length > 40 * 1024 * 1024) throw const FormatException('Library is too large');
      }
      final value = Map<String, dynamic>.from(jsonDecode(utf8.decode(bytes.takeBytes())) as Map);
      if (value['version'] != 1) throw const FormatException('Host API version not supported');
      return value;
    } finally {
      client.close(force: true);
    }
  }
}

Future<Process?> launchStream(HostSettings s, Library lib, Game game) async {
  if (Platform.isAndroid) {
    await const MethodChannel('nightshift/stream').invokeMethod('launch', {
      'hostName': lib.hostName, 'hostUuid': lib.hostUuid,
      'gameName': game.name, 'gameUuid': game.uuid,
    });
    return null;
  }
  if (Platform.isWindows) {
    if (game.name.startsWith('-') || lib.hostAddress.startsWith('-')) {
      throw const FormatException('Invalid streaming argument.');
    }
    if (!await File(s.desktopExe).exists()) {
      throw const FileSystemException('Desktop streaming client not found. Check Settings.');
    }
    return Process.start(s.desktopExe, ['stream', lib.hostAddress, game.name],
        runInShell: false, mode: ProcessStartMode.detached);
  }
  throw UnsupportedError('Use the Android or Windows build.');
}
