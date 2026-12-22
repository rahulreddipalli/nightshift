import 'package:flutter_test/flutter_test.dart';
import 'package:nightshift/core.dart';

void main() {
  test('Wake-on-LAN packet repeats MAC sixteen times', () {
    final p = magicPacket('00:11:22:33:44:55');
    expect(p.length, 102);
    expect(p.take(6), everyElement(255));
    for (var i = 0; i < 16; i++) {
      expect(p.skip(6 + i * 6).take(6), [0,17,34,51,68,85]);
    }
  });
  test('Reject invalid MAC', () {
    expect(() => magicPacket('invalid'), throwsFormatException);
  });
  test('Parse library', () {
    final lib = Library.fromJson({'host_name':'PC','host_uuid':'','host_address':'pc.local',
      'games':[{'id':'a','name':'Game','app_uuid':null,'cover':null}]});
    expect(lib.games.single.name, 'Game');
  });
  test('Refuse unencrypted API', () {
    expect(() => const HostSettings(url:'http://pc.local', token:'x').validate(), throwsFormatException);
  });
}
