import 'dart:convert';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';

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
    if (!validIPv4(broadcast)) {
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


bool validIPv4(String input) {
  final parts = input.split('.');
  return parts.length == 4 && parts.every((p) {
    final n = int.tryParse(p);
    return RegExp(r'^[0-9]{1,3}$').hasMatch(p) && n != null && n >= 0 && n <= 255;
  });
}
