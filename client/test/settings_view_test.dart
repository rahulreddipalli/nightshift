import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightshift/settings_view.dart';

void main() {
  testWidgets('Settings uses inline sliders, numeric entry and separate advanced page', (tester) async {
    final writes = <List<Object>>[];
    final slider = <String,dynamic>{
      'key':'seekbar_bitrate_kbps','title':'Video bitrate','kind':'slider',
      'value':100000,'min':500,'max':300000,'manualMax':9999000,'divisor':1000,'step':500,'suffix':'Mbps',
    };
    final pages = <Map<String,dynamic>>[
      {'id':'performance','title':'Streaming performance','summary':'Bitrate and codec',
        'basic':[slider], 'advanced':[{'key':'low_latency','title':'Low latency','kind':'toggle','value':false}]},
    ];
    await tester.pumpWidget(MaterialApp(home:Scaffold(body: EchoSettingsView(
      demo:true,demoEnabled:true,onDemo:(_){},
      load:() async => pages,
      change:(key,value) async { writes.add([key,value]); slider['value']=value; return pages; },
      action:(_) async => pages,
    ))));
    await tester.pumpAndSettle();
    expect(find.text('Demo mode'),findsOneWidget);
    await tester.tap(find.text('Streaming performance'));
    await tester.pumpAndSettle();
    expect(find.byType(Slider),findsOneWidget);
    expect(find.byType(AlertDialog),findsNothing);
    await tester.tap(find.text('100 Mbps'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '320.5');
    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();
    expect(writes.single,['seekbar_bitrate_kbps',320500]);
    expect(find.text('320.5 Mbps'),findsOneWidget);
    await tester.ensureVisible(find.text('Advanced settings'));
    await tester.tap(find.text('Advanced settings'));
    await tester.pumpAndSettle();
    expect(find.text('Low latency'),findsOneWidget);
    await tester.tap(find.byTooltip('Back to category'));
    await tester.pumpAndSettle();
    expect(find.text('Video bitrate'),findsOneWidget);
  });

  testWidgets('Resolution presets and custom selection are inline', (tester) async {
    final writes = <List<Object>>[];
    final resolution = <String,dynamic>{
      'key':'list_resolution','title':'Resolution','kind':'choice','value':'1920x1080',
      'customKey':'edit_diy_w_h','customValue':'',
      'options':[{'value':'1920x1080','label':'1080p'},{'value':'3840x2160','label':'4K'}],
    };
    await tester.pumpWidget(MaterialApp(home:Scaffold(body: InlineSettingChoice(
      setting:resolution,enabled:true,
      write:(k,v) async { writes.add([k,v]); return true; },
    ))));
    await tester.tap(find.text('4K'));
    await tester.pumpAndSettle();
    expect(writes.first,['list_resolution','3840x2160']);
    await tester.tap(find.text('Custom resolution'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField),'5120x2160');
    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();
    expect(writes.last,['edit_diy_w_h','5120x2160']);
    expect(find.byType(AlertDialog),findsNothing);
  });
}
