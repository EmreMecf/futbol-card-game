// Flutter widget playtest. No server, purchases, analytics or answer-key API.
// All model choices come from the rendered Academy UI. The harness loads
// checkpoints independently, selects the requested position, scrolls and taps.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:futbol_card/core/auth/session_manager.dart';
import 'package:futbol_card/core/di/injection.dart';
import 'package:futbol_card/core/theme/app_theme.dart';
import 'package:futbol_card/ui_v21/screens/tutorial/v21_academy_screen.dart';
import 'package:futbol_card/ui_v21/ui_v21.dart';
import '../../test/goldens/sahte_veri.dart' show goldenSession;
import '../../test/ui_v21/v21_test_support.dart' show loadV21Fonts;

const frame = Key('playtest-frame');
const root = 'build/playtest';
const settle = Duration(milliseconds: 330);
typedef Move = ({String who, int power, String tier, String tactic});

Future<void> tap(WidgetTester t, Finder f) async {
  await t.ensureVisible(f.last);
  await t.pump(settle);
  expect(f.hitTestable(), findsWidgets);
  await t.tap(f.hitTestable().last);
  await t.pump(settle);
  await t.pump(const Duration(milliseconds: 80));
}

Future<void> shot(WidgetTester t, String name) async {
  await t.pump(settle);
  final r = t.renderObject<RenderRepaintBoundary>(find.byKey(frame));
  await t.runAsync(() async {
    final image = await r.toImage();
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$root/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
    image.dispose();
  });
}

List<String> words(WidgetTester t) => t.widgetList<Text>(find.byType(Text))
    .map((e) => e.data ?? '').where((s) => s.isNotEmpty).toList();

Future<void> open(WidgetTester t, int lesson) async {
  await t.pumpWidget(const SizedBox.shrink());
  final uid = getIt<SessionManager>().userId!;
  SharedPreferences.setMockInitialValues({'captain_academy_v1_$uid':lesson-1});
  await t.pumpWidget(MaterialApp(debugShowCheckedModeBanner:false,theme:AppTheme.dark,
    home:const RepaintBoundary(key:frame,child:V21AcademyScreen())));
  await t.pump(settle);
  await t.pump(settle);
  if (lesson==1) {
    await tap(t,find.text('BAŞLAYALIM'));
    await tap(t,find.widgetWithText(ChoiceChip,'Defans'));
  }
  expect(find.text('ALIŞTIRMA $lesson/9'),findsOneWidget);
}

List<Move> options(WidgetTester t) {
  final cards=t.widgetList<V21PlayerCard>(find.byType(V21PlayerCard)).where((w)=>w.onTap!=null);
  final chips=t.widgetList<ChoiceChip>(find.byType(ChoiceChip)).where((c)=>c.onSelected!=null);
  return [for(final card in cards) for(final chip in chips)
    (who:card.name,power:card.power,tier:V21Rarity.of(card.tier).name,tactic:(chip.label as Text).data!)];
}

Future<Map<String,dynamic>> tryMove(WidgetTester t,Move m) async {
  final card = find.byWidgetPredicate((w)=>w is V21PlayerCard && w.name==m.who && w.onTap!=null);
  await tap(t,card);
  if (find.textContaining('Bu kart doğru mevkide değil').evaluate().isNotEmpty) {
    return {'result':'position','tip':'Bu kart doğru mevkide değil.'};
  }
  if (!m.tactic.startsWith('Taktik Yok')) {
    await tap(t,find.widgetWithText(ChoiceChip,m.tactic));
  }
  await tap(t,find.text('KARTI OYNA'));
  final view=words(t);
  final win=view.contains('TURU KAZANDIN');
  final retry=view.contains('BİR DAHA DENE');
  final pass=view.contains('HARİKA!');
  expect(pass!=retry,isTrue);
  final score=view.firstWhere((s)=>RegExp(r'^\d+\s+:\s+\d+$').hasMatch(s),orElse:()=>'');
  return {
    'result':pass?'pass':win?'win_retry':'retry',
    'text':view.where((s)=>['TURU KAZANDIN','BERABERLİK','TURU KAYBETTİN','BİR DAHA DENE','HARİKA!'].contains(s)).join(' / '),
    'score':score,
    if (retry) 'tip':view[view.indexOf('BİR DAHA DENE')+1],
  };
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    dotenv.loadFromString(envString:'ENABLE_LOGGING=false');
    await loadV21Fonts();
    Directory(root).createSync(recursive:true);
    await getIt.reset();
    getIt.registerSingleton<SessionManager>(await goldenSession());
  });
  tearDownAll(() async {await getIt.reset();});
  testWidgets('First lesson evidence and resume checkpoint', (t) async {
    t.view.devicePixelRatio=1;
    addTearDown(t.view.reset);
    for(final size in [const Size(360,640),const Size(390,844),const Size(430,900)]) {
      t.view.physicalSize=size;
      await open(t,1);
      final w=size.width.toInt();
      final button=find.text('KARTI OYNA');
      final pos=t.getRect(button).center.dy.round();
      final inView=button.hitTestable().evaluate().isNotEmpty;
      print('LAYOUT w=$w h=${size.height} buttonY=$pos visible=$inView');
      if(w==390) await shot(t,'before');
      final m=options(t).firstWhere((m)=>m.power==76 && m.tactic.startsWith('Kontra'));
      final result=await tryMove(t,m);
      print('CHECK w=$w ${jsonEncode(result)}');
      if(w==390) {
        final outcome=find.text('TURU KAZANDIN');
        if(outcome.evaluate().isNotEmpty) {
          await Scrollable.ensureVisible(t.element(outcome.first),alignment:0.25);
          await t.pump(settle);
        }
        await shot(t,'result');
      }
      if (result['result']=='win_retry') {
        await tap(t,find.text('TEKRAR DENE'));
        final again=await tryMove(t,options(t).firstWhere((m)=>m.power==76 && m.tactic.startsWith('Taktik Yok')));
        expect(again['result'],'pass');
        print('CORRECTION w=$w ${jsonEncode(again)}');
      }
    }
    await open(t,4);
    final c=options(t).firstWhere((m)=>m.power==71 && m.tactic.startsWith('Kontra'));
    expect((await tryMove(t,c))['result'],'pass');
    await tap(t,find.text('SONRAKİ'));
    await t.pump(settle);
    await t.pumpWidget(const SizedBox.shrink());
    await t.pumpWidget(MaterialApp(theme:AppTheme.dark,home:const V21AcademyScreen()));
    await t.pump(settle);
    await t.pump(settle);
    expect(find.text('ALIŞTIRMA 5/9'),findsOneWidget);
    print('RESUME=5/9');
    await t.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('100 bounded choices on real Flutter academy widgets', (t) async {
    t.view.devicePixelRatio=1;
    t.view.physicalSize=const Size(390,844);
    addTearDown(t.view.reset);
    final focus=Platform.environment['ARENA_FOCUS']=='first';
    final file=File(focus?'$root/control.jsonl':'$root/trace.jsonl')..writeAsStringSync('');
    final paired=File('$root/paired.jsonl')..writeAsStringSync('');
    const replacement='Bu tur sadece kart oyna. 76 gücündeki defansı seç. Taktik Yok seçili kalsın. KARTI OYNA düğmesine bas.';
    final agent=(await t.runAsync(() async {
      final p=await Process.start('python',['-u','tool/arena_lab/player.py']);
      p.stderr.transform(utf8.decoder).listen((s)=>stderr.write(s));
      final it=StreamIterator(p.stdout.transform(utf8.decoder).transform(const LineSplitter()));
      if(!await it.moveNext().timeout(const Duration(seconds:90)) || it.current!='READY') {
        p.kill(); throw StateError('AI player startup failed');
      }
      return (p:p,it:it);
    }))!;
    try {
      for(var profile=0;profile<10;profile++) {
        for(var i=1;i<=10;i++) {
          final lesson=i==10?1:i;
          if (focus && lesson!=1) continue;
          final seed=12345+100*profile+i;
          await open(t,lesson);
          final opts=options(t)..shuffle(Random(seed));
          final screen=words(t).where((x)=>x.length>45 || x.startsWith('ENERJİ ') || x.contains('KARTINI SEÇ')).join(' ');
          final moves=<String>[];
          for(final m in opts){
            final card=t.widget<V21PlayerCard>(find.byWidgetPredicate((w)=>w is V21PlayerCard && w.name==m.who));
            moves.add('${String.fromCharCode(65+moves.length)}. ${card.position.code} ${m.tier} ${m.power} + ${m.tactic}');
          }
          final input={'screen':screen,'profile':profile,'moves':moves,'seed':seed,'feedback':''};
          Future<int> infer(Map<String,dynamic> request) async {
            return (await t.runAsync(() async {
            agent.p.stdin.writeln(jsonEncode(request));
            await agent.p.stdin.flush();
            if (!await agent.it.moveNext().timeout(const Duration(seconds:60))) throw StateError('no AI selection');
            return jsonDecode(agent.it.current)['pick'] as int;
          }))!;
          }
          final idx=await infer(input);
          final m=opts[idx];
          final result=await tryMove(t,m);
          final row={'profile':profile,'i':i,'lesson':lesson,'input':input,'selected':moves[idx],...result};
          file.writeAsStringSync('${jsonEncode(row)}\n',mode:FileMode.append,flush:true);
          print('PLAY $profile $i ${moves[idx]} ${result["result"]}');
          if (lesson==1) {
            final body=screen.indexOf('ENERJİ ');
            if (body<=0) throw StateError('Coach text missing');
            final revised={...input,'screen':'$replacement ${screen.substring(body)}'};
            final choice=await infer(revised);
            await open(t,1);
            final revisedResult=await tryMove(t,opts[choice]);
            final comparison={'profile':profile,'i':i,'original':row,
              'variant':{'input':revised,'selected':moves[choice],...revisedResult}};
            paired.writeAsStringSync('${jsonEncode(comparison)}\n',mode:FileMode.append,flush:true);
            print('PAIRED $profile $i ${result["result"]} ${revisedResult["result"]}');
          }
        }
      }
      expect(file.readAsLinesSync().length,focus?20:100);
      expect(paired.readAsLinesSync().length,20);
    } finally {
      agent.p.kill();
      await t.pumpWidget(const SizedBox.shrink());
    }
  },timeout:const Timeout(Duration(minutes:23)));
}
