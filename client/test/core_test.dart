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
  test('Saved Origins remain visible offline; only online unsaved PCs are discovered', () {
    final snapshot = OriginSnapshot.fromJson({'ready':true, 'scanning':true, 'hosts':[
      {'uuid':'saved','name':'Sleeping PC','address':'192.168.1.50','state':'offline','saved':true,'paired':false,'canWake':true},
      {'uuid':'new','name':'New PC','address':'192.168.1.51','state':'online','saved':false,'paired':false},
      {'uuid':'stale','name':'Old discovery','address':'192.168.1.52','state':'offline','saved':false,'paired':false},
    ]});
    expect(snapshot.saved.single.uuid, 'saved');
    expect(snapshot.saved.single.connectionLabel, 'Offline');
    expect(snapshot.discovered.single.uuid, 'new');
    expect(snapshot.discovered.single.connectionLabel, 'Available to pair');
  });
  test('Manual address accepts host and custom port, rejects unexpected URI components', () {
    expect(parseOriginAddress('192.168.1.50').port, 47989);
    expect(parseOriginAddress('pc.local:48000').host, 'pc.local');
    expect(parseOriginAddress('pc.local:48000').port, 48000);
    expect(() => parseOriginAddress('pc.local/path'), throwsFormatException);
    expect(() => parseOriginAddress('evil@pc.local'), throwsFormatException);
  });
  test('Native games preserve numeric IDs and HDR', () {
    final g = Game.fromJson({'id':'pc:1','name':'Game','app_uuid':null,'app_id':1,'hdr':true});
    expect(g.nativeId, 1);
    expect(g.hdr, true);
  });
  test('Native playback matches host app identities rather than Steam IDs', () {
    final session = NativeOriginSession.fromJson({
      'hostUuid': 'pc', 'appId': 42, 'appUuid': 'app-uuid',
    });
    expect(session.hostUuid, 'pc');
    expect(session.matches(const Game('game', 'Game', 'app-uuid', null)), isTrue);
    expect(session.matches(const Game('legacy', 'Legacy', null, null, nativeId: 42)), isTrue);
    expect(session.matches(const Game('other', 'Other', 'other-uuid', null, nativeId: 42)), isFalse);
    expect(session.matches(const Game('steam', 'Steam', null, null, steamAppId: 42)), isFalse);
  });

}
