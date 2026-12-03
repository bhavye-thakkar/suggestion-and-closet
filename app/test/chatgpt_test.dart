// Sign in with ChatGPT against a pretend OpenAI (no account, no network; the keys are made up for this file), the message and
// the answer reader (the same cases as backend/src/suggest.rs), and the sheet on every screen size.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:closet_rail/catalog.dart' show startingCloset;
import 'package:closet_rail/chatgpt.dart';
import 'package:closet_rail/chatgpt_sheet.dart';
import 'package:closet_rail/garment.dart';
import 'package:closet_rail/shop.dart';
import 'package:closet_rail/stylist.dart';
import 'package:closet_rail/suggest.dart';
import 'package:closet_rail/weather.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'layout_test.dart' show realFonts, sizes;
import 'shop_layout_test.dart' show bigEnough;

const kKey = (n: 'zHHBsPf3jUpEld2vfenRk2ymQErZrCsrBWuKV2r-GaqyPnpuPSYWy1PNnwnc1L-bFaiq6ZdyKHVT2iDe1ZY41S_kQQtEU5oEyH7EaUlCoqfHuqF5AuKX0KfgEz10hApn4zUm9rWdgRHoIWr80Wiiy2OjAzhPNTzXSIV1C3KoJBJJEJiefdKMTnzBjXOEPxTaICJYCCqF5nsQnmLhPtPhJmrN4okjZUyUDB24VZ97ATiRHNdjfnhy4o4NDjXtXdJcKFDbwKgk7pS_Q_136N1IT_e_cdB4Rs_9oxxSgVh5m683eQbYJKsnwx3nzEmyiaGddtDrgTH742QNnprBsLaYXQ', d: 'J-jfCEZnx2ejmuPjQb-2v0I69BsIghENPWogX-9NekI1uHea9InucjPCVJUOzGM5CZHbB22eheJdg5veFDDWmFtYghAKfw12eJMykWERRoJdPYQPBO6p9zwGRIs_JxWG8TYrjIaooA0YVQm3H8P-35hsNpEz-S8O0aPn1NvFkgC8eqoPzYCGXGig5ZG-TVBjC1L6ptPjDMElu_5EaURtnaf7t2Xuc0ua4-5djhqaOECTX2WXLOv5LxUJuqvkalkJyyvxsQFg7nVS7TevE-lkAdWI9xX13UYQ1_9P5KbmqU-1da-wTmYHEtX5zvHGb_iZPHtu3KkZ5cfHgaJy4JUqmw');
const kForged = (n: 'nM8VfH6KPqyNOGGwMkmyZf7V22mjPuUMbUpl-5f4Sy9IZFnZMXKaGn1z8RLl1fqj0hS0vRbC8hIEusQ0dqNYUm5OAqBS68LASa-JvVSypP4AkTCQ4XSYLlyeSbijeD63mY0s6Ui6Ley7J5jy0mRT76Ot2K_jdvCKOgL0lQ8ZAi_GFDZe-v_8WaE8KrOQ4w2UAB0mP0j54M2H7IRIGq5PjDCqovt43TMgaG6nutYppLvEUDYwF0J209ntolgSjoqctp6T5DGAt6oMCgwE7Iwew4yY4zsSOeKCexU2B9MAZw3IKg-A86drPaOtuqrfOOfyFObZEdRfu8PKdldT3o3xuQ', d: 'F7ETDDz7KqZ77LuXuTVYyp_C1HSEuV02cDHIMEfg-A0UCTNpBRdNULjJInCKQLbudvBxcUtF13ig9c3spkseLlAjobJy7NN_JXLr4urv1c1ZrRYTIbkxv_l24ekPa7zAFSdXFIUMOiGVElHByEdnxiJrAvzqJ1-G5uZo6Td_fgyYly2HD9yyUSAdiAeMPL58btnW3bWJFC2N2KnQd-UIJKPgSfyMjQ62pNTk-x21uuocV3xGvTzf66V4QhkMDCzPFrN6kwVU3MmQfWI5PjkVVs1XEdQxm_u9aaqeU8AJL5R6xHbBD_KF3BYkgeeOVanj1gSJTxphsIwsZvjd61ldTQ');

List<int> un64(String s) => base64Url.decode(base64Url.normalize(s));
String b64(List<int> b) => base64Url.encode(b).replaceAll('=', '');
BigInt big(String s) => un64(s).fold(BigInt.zero, (n, x) => (n << 8) | BigInt.from(x));

String signed(Map<String, Object?> body, ({String n, String d}) key, {String alg = 'RS256'}) {
  final p = [for (final o in [{'alg': alg, 'kid': 'k'}, body]) b64(utf8.encode(jsonEncode(o)))].join('.');
  final em = BigInt.parse('0001${'ff' * 202}003031300d060960864801650304020105000420${sha256.convert(ascii.encode(p))}', radix: 16);
  final s = em.modPow(big(key.d), big(key.n)).toRadixString(16).padLeft(512, '0');
  return '$p.${b64([for (var i = 0; i < 512; i += 2) int.parse(s.substring(i, i + 2), radix: 16)])}';
}

/// The browser coming back to Ambara; the status it got. (A socket: widget tests answer 400 to every HttpClient.)
Future<int> visit(String url) async {
  final u = Uri.parse(url), s = await Socket.connect('127.0.0.1', u.port);
  s.write('GET ${u.path}?${u.query} HTTP/1.1\r\nHost: 127.0.0.1\r\nConnection: close\r\n\r\n');
  final all = await s.cast<List<int>>().transform(utf8.decoder).join();
  s.destroy();
  return int.parse(all.split(' ')[1]);
}

class OpenAi {
  final starts = <Map<String, String>>[], asked = <Map<String, Object?>>[], posts = <Map<String, String>>[];
  var key = kKey, badCodes = 0, revoked = 0, tokens = 0, oldTokens = 0, fronts = 0;
  String scope = 'openid chatgpt.tokens.use.direct', sub = 'me', alg = 'RS256', refresh = 'ok';
  Map<String, String> back = {'client_id': 'oaiapp_x'};
  Map<String, Object?> claims = {};
  http.Response? refuse;
  List<String> events = [
    jsonEncode({'type': 'response.output_text.delta', 'delta': 'PICK P1 '}),
    jsonEncode({'type': 'response.output_text.delta', 'delta': 'BECAUSE ₹'}),
    jsonEncode({'type': 'response.completed', 'response': <String, Object?>{}}),
  ];
  String? kept;
  Completer<void>? hold; // a renewal waits for it
  DateTime now = DateTime(2026, 12, 2, 18);

  Future<http.StreamedResponse> _answer(http.BaseRequest q, http.ByteStream body) async {
    final text = await body.bytesToString();
    http.StreamedResponse say(http.Response r) => http.StreamedResponse(Stream.value(r.bodyBytes), r.statusCode);
    http.StreamedResponse json(Object o, [int code = 200]) => say(http.Response(jsonEncode(o), code));
    switch ('${q.url}') {
      case 'https://auth.openai.com/.well-known/jwks.json':
        return json({'keys': [{'kty': 'RSA', 'kid': 'k', 'n': kKey.n, 'e': 'AQAB'}]});
      case 'https://auth.openai.com/api/accounts/oauth/revoke':
        revoked++;
        return json({});
      case 'https://auth.openai.com/api/accounts/oauth/token':
        final f = Uri.splitQueryString(text);
        posts.add(f);
        expect(f['client_id'], 'oaiapp_x');
        expect(f['resource'], 'https://api.openai.com/v1');
        if (f['grant_type'] == 'refresh_token') {
          await hold?.future;
          if (refresh != 'ok') return json({'error': refresh}, 400);
          return json({'access_token': 'A${++tokens}', 'refresh_token': 'R$tokens', 'expires_in': 3600});
        }
        if (badCodes-- > 0) return json({'error': 'invalid_grant'}, 400);
        final p = starts.last;
        expect(b64(sha256.convert(ascii.encode(f['code_verifier']!)).bytes), p['code_challenge']);
        expect(f['redirect_uri'], p['redirect_uri']);
        return json({
          'access_token': 'A${++tokens}', 'refresh_token': 'R$tokens', 'expires_in': 3600, 'scope': scope,
          'id_token': signed({'iss': 'https://auth.openai.com', 'aud': 'oaiapp_x', 'exp': now.millisecondsSinceEpoch / 1000 + 60, 'nonce': p['nonce'], 'sub': sub, 'email': 'a@b.c', ...claims}, key, alg: alg),
        });
      case 'https://api.openai.com/v1/models':
        return json({'models': [{'slug': 'big', 'visibility': 'list'}, {'slug': 'x-luna', 'visibility': 'list'}, {'slug': 'hidden-mini', 'visibility': 'hide'}]});
      case 'https://api.openai.com/v1/responses':
        if (oldTokens-- > 0) return json({'error': {'code': 'token_expired'}}, 401);
        asked.add({...jsonDecode(text) as Map<String, Object?>, 'auth': q.headers['authorization']});
        if (refuse case final r?) return say(r);
        final all = utf8.encode([for (final e in events) 'event: x\ndata: $e\n\n'].join());
        // cut in the middle of the ₹
        final cut = all.indexOf(0xe2) + 1;
        return http.StreamedResponse(Stream.fromIterable([Uint8List.fromList(all.sublist(0, cut)), Uint8List.fromList(all.sublist(cut))]), 200);
    }
    fail('asked ${q.url}');
  }

  late final client = MockClient.streaming(_answer);

  Future<bool> page(Uri u) async {
    final p = u.queryParameters, to = p['redirect_uri']!;
    starts.add(p);
    expect(u.replace(query: ''), Uri.parse('https://auth.openai.com/api/accounts/authorize?'));
    expect(Uri.parse(to).host, '127.0.0.1');
    unawaited(() async {
      expect(await visit('$to?code=c&state=wrong'), 404, reason: 'someone else’s callback');
      expect(await visit('$to?${Uri(queryParameters: {'state': p['state'], 'code': 'c', ...back}).query}'), 200);
    }());
    return true;
  }

  ChatGpt make() => ChatGpt(client: client, read: () async => kept, write: (s) async => kept = s, open: page, front: () async => fronts++, now: () => now);
  Map<String, Object?> get record => jsonDecode(kept!) as Map<String, Object?>;
}

void main() {
  final cases = jsonDecode(File('test/suggest_cases.json').readAsStringSync()) as Map<String, Object?>;
  Brief brief(Map<String, Object?> b) => Brief(
        want: b['want']! as String,
        maxPrice: b['maxPrice'] as int?,
        size: b['size'] as String?,
        day: b['day'] as String?,
        finds: [
          for (final f in (b['finds']! as List).cast<Map<String, Object?>>())
            (name: f['name']! as String, brand: f['brand'] as String?, store: f['store']! as String, price: f['price']! as int, colour: f['colour'] as String?)
        ],
        closet: [
          for (final p in (b['closet']! as List).cast<Map<String, Object?>>())
            (id: p['id']! as String, slot: p['slot']! as String, name: p['name']! as String, colour: p['colour'] as String?, pattern: p['pattern'] as String?)
        ],
      );
  final b = brief(cases['brief']! as Map<String, Object?>);

  test('the message is the shared case’s, letter for letter; an answer is read by its codes only', () {
    expect(draft(b), cases['text']);
    for (final a in (cases['answers']! as List).cast<Map<String, Object?>>()) {
      final r = readAnswer(a['say']! as String, b);
      expect({'picks': [for (final p in r.picks) {'find': p.find, 'wear': p.wear, 'why': p.why}], 'none': r.none, 'ignored': r.ignored},
          {for (final k in ['picks', 'none', 'ignored']) k: a[k]}, reason: '${a['say']}');
    }
    final form = readAnswer(draft(b)!.replaceAll('PICK P9', ''), b);
    expect([form.picks, form.none], [isEmpty, null], reason: 'the message repeated back picks nothing');
    expect(draft(Brief(want: 'x', finds: const [], closet: b.closet)), null);
  });

  test('only what can be worn is told: not in the wash, and for the day’s weather', () {
    RailGarment g(String id, String name, [String status = 'available']) => RailGarment(id: id, name: name, description: '', image: '', tag: '', status: status);
    final closet = {
      kTop: [g('t1', 'White linen shirt'), g('t2', 'Navy tee', 'washing'), g('t3', 'Grey puffer jacket')],
      kShoes: [g('f1', 'Brown suede loafers'), g('f2', 'White sneakers')],
    };
    List<String> ids(DayWeather? d) => [for (final p in wearable(closet, d)) p.id];
    const hot = DayWeather(date: '', code: 0, hi: 34, lo: 26, feelsHi: 36, feelsLo: 27), rain = DayWeather(date: '', code: 63, hi: 30, lo: 25, feelsHi: 32, feelsLo: 25, rainChance: 80);
    expect(ids(null), ['t1', 't3', 'f1', 'f2']);
    expect(ids(hot), ['t1', 'f1', 'f2']);
    expect(ids(rain), ['f2'], reason: 'linen and suede stay in');
    expect(dayWords(rain), '30° / 25°, rain 80%');
  });

  test('signs in: registers once, keeps the sign-in, comes back to the front, signs out', () async {
    final o = OpenAi(), c = o.make();
    await c.load();
    expect([c.on, c.known], [false, false]);
    await c.signIn();
    expect([c.problem?.words, c.on, c.email, c.busy, o.fronts], [null, true, 'a@b.c', false, 1]);
    final s = o.starts.single;
    expect([s['client_id'], s['agent_name_hint'], s['code_challenge_method'], s['prompt']], ['dynamic_agent_client', 'Ambara', 'S256', null]);
    expect(s['ext_agent_host_id'], matches(r'^urn:uuid:[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$'));
    expect(o.record['client'], 'oaiapp_x');

    await c.tell();
    final again = o.make(); // the app was closed
    await again.load();
    expect([again.on, again.told], [true, true]);
    await again.signOut();
    expect([again.on, again.known, o.revoked, again.problem], [false, true, 1, null]);
    expect(o.record.keys.toSet(), {'host', 'client', 'sub', 'told'}, reason: 'no token, name or e-mail stays');

    await again.signIn();
    expect([again.on, o.starts.last['client_id'], o.starts.last['agent_name_hint']], [true, 'oaiapp_x', null], reason: 'not a second app');
    expect(o.starts.last['ext_agent_host_id'], s['ext_agent_host_id']);
    await again.signOut();
    await again.signIn(another: true);
    expect([again.on, o.starts.last['client_id']], [true, 'dynamic_agent_client']);
  });

  test('a refused first code is answered once with a fresh sign-in under the issued id, never a loop', () async {
    final o = OpenAi()..badCodes = 1, c = o.make();
    await c.signIn();
    expect([c.on, [for (final s in o.starts) s['client_id']], o.fronts], [true, ['dynamic_agent_client', 'oaiapp_x'], 1]);
    final p = OpenAi()..badCodes = 9, d = p.make();
    await d.signIn();
    expect([d.on, p.starts.length, d.problem!.words], [false, 2, 'OpenAI refused the sign-in (invalid_grant).']);
  });

  test('nothing is kept of an answer that doesn’t pass its checks', () async {
    for (final (why, wrong) in <(String, void Function(OpenAi))>[
      ('forged', (o) => o.key = kForged),
      ('another algorithm', (o) => o.alg = 'none'),
      ('another app', (o) => o.claims = {'aud': 'oaiapp_y'}),
      ('another issuer', (o) => o.claims = {'iss': 'https://evil.example'}),
      ('an old sign-in', (o) => o.claims = {'nonce': 'x'}),
      ('out of date', (o) => o.claims = {'exp': o.now.millisecondsSinceEpoch / 1000 - 400}),
    ]) {
      final o = OpenAi(), c = o.make();
      wrong(o);
      await c.signIn();
      expect([c.on, c.problem!.words, o.revoked], [false, 'OpenAI’s answer didn’t pass its checks. Nothing was kept.', 1], reason: why);
      expect(o.kept, isNot(contains('"A1"')), reason: why);
    }
    for (final (back, words) in [
      ({'error': 'access_denied'}, 'ChatGPT wasn’t allowed, or this plan can’t be used in other apps.'),
      ({'client_id': 'dynamic_agent_client'}, 'OpenAI’s answer didn’t fit this sign-in. Try again.'),
      (<String, String>{}, 'OpenAI’s answer didn’t fit this sign-in. Try again.'),
    ]) {
      final o = OpenAi()..back = back, c = o.make();
      await c.signIn();
      expect([c.on, c.problem!.words, o.posts], [false, words, isEmpty]);
    }
  });

  test('signed in but the plan not allowed: not on, and asked for again the next time', () async {
    final o = OpenAi()..scope = 'openid email', c = o.make();
    await c.signIn();
    expect([c.on, c.problem!.words, o.revoked], [false, startsWith('You signed in, but'), 1]);
    o.scope = 'openid chatgpt.tokens.use.direct';
    await c.signIn();
    expect([c.on, o.starts.last['prompt'], o.starts.last['client_id']], [true, 'consent', 'oaiapp_x']);
    await c.signOut();
    o.sub = 'someone else';
    await c.signIn();
    expect([c.on, c.problem!.words], [false, startsWith('That is another ChatGPT account')]);
  });

  test('Stop ends the wait for the browser', () async {
    final o = OpenAi(), c = ChatGpt(client: o.client, read: () async => null, write: (_) async {}, open: (_) async => true, front: () async {});
    final going = c.signIn();
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(c.busy, true);
    c.cancel();
    await going;
    expect([c.busy, c.problem!.words], [false, 'Sign-in stopped.']);
  });

  test('asks: these words and nothing else, unsaved, the smallest model; the ₹ cut in two is whole', () async {
    final o = OpenAi(), c = o.make();
    await expectLater(c.ask('hi'), throwsA(isA<GptError>()), reason: 'not signed in');
    await c.signIn();
    expect(await c.ask('hi'), 'PICK P1 BECAUSE ₹');
    expect(o.asked.single, {
      'model': 'x-luna', 'store': false, 'stream': true, 'auth': 'Bearer A1',
      'input': [{'role': 'user', 'content': 'hi'}],
    });

    o.now = o.now.add(const Duration(minutes: 59)); // nearly over: renewed first, once for both
    await Future.wait([c.ask('a'), c.ask('b')]);
    expect([o.asked.last['auth'], o.posts.where((p) => p['grant_type'] == 'refresh_token').length], ['Bearer A2', 1]);
    expect(o.record['refresh'], 'R2');
    o.oldTokens = 1; // refused all the same: renewed, and once more
    await c.ask('c');
    expect(o.asked.last['auth'], 'Bearer A3');
    o.oldTokens = 9;
    await expectLater(c.ask('d'), throwsA(isA<GptError>().having((e) => e.words, 'words', startsWith('ChatGPT didn’t accept'))));
    expect(o.oldTokens, 7, reason: 'two tries, never a loop');
    o.oldTokens = 0;
    o.now = o.now.add(const Duration(days: 40));
    o.refresh = 'server_error';
    await expectLater(c.ask('e'), throwsA(isA<GptError>()));
    expect(c.on, true, reason: 'a hiccup doesn’t sign anyone out');
    o.refresh = 'invalid_grant';
    await expectLater(c.ask('f'), throwsA(isA<GptError>().having((e) => e.words, 'words', startsWith('Your ChatGPT sign-in has ended'))));
    expect(c.on, false);
  });

  test('signed out while a renewal is under way: it stays so, and the new session is ended too', () async {
    final o = OpenAi(), c = o.make();
    await c.signIn();
    o.now = o.now.add(const Duration(hours: 2));
    o.hold = Completer();
    final answer = expectLater(c.ask('hi'), throwsA(isA<GptError>().having((e) => e.words, 'words', 'Continue with ChatGPT first.')));
    await pumpEventQueue();
    await c.signOut();
    o.hold!.complete();
    await answer;
    expect([c.on, o.revoked, o.asked, o.record.containsKey('access')], [false, 2, isEmpty, false]);
  });

  test('a refusal, a limit and a cut-off answer are said in words', () async {
    final o = OpenAi(), c = o.make();
    await c.signIn();
    Future<void> says(String words, {bool usage = false}) =>
        expectLater(c.ask('hi'), throwsA(isA<GptError>().having((e) => e.words, 'words', startsWith(words)).having((e) => e.usage, 'usage', usage)));
    o.refuse = http.Response(jsonEncode({'error': {'code': 'subscription_sharing_user_not_eligible'}}), 403);
    await says('This ChatGPT plan can’t be used');
    o.refuse = http.Response('{"detail":"no"}', 503);
    await says('ChatGPT isn’t answering');
    o.refuse = null;
    o.events = [jsonEncode({'type': 'response.output_text.delta', 'delta': '₹'}), jsonEncode({'type': 'response.failed', 'response': {'error': {'code': 'subscription_sharing_usage_limit_exceeded'}}})];
    await says('Usage limit reached', usage: true);
    o.events = o.events.take(1).toList();
    await says('ChatGPT’s answer was cut off');
  });

  final closet = startingCloset();
  final finds = [
    for (var i = 0; i < 24; i++)
      Product(store: 'myntra', id: '$i', name: 'White linen shirt with a long name number $i', url: 'https://www.myntra.com/x/$i/buy', price: i == 1 ? 0 : 999 + i, brand: 'Lane', colour: 'White')
  ];
  final want = Want(id: 'w', words: 'white linen shirt', maxPrice: 1500, size: 'M');

  test('20 finds at most, none without a price', () {
    final (b, some) = briefFor(want, finds, closet, null);
    expect([b.finds.length, some.length, some[1].id, b.finds.first.store], [20, 20, '2', 'Myntra']);
  });

  testWidgets('the sheet: sign in, read, send, picks with Ambara’s own prices and links; on every size, 48 dp', (tester) async {
    await tester.runAsync(realFonts);
    final o = OpenAi(), opened = <Uri>[], was = chatGpt;
    addTearDown(() => chatGpt = was);
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final signedIn = jsonEncode({'host': 'h', 'client': 'oaiapp_x', 'sub': 'me', 'email': 'a.long.name@example.com', 'access': 'A', 'refresh': 'R', 'until': DateTime(2030).millisecondsSinceEpoch, 'plan': true});
    for (final dp in sizes) {
      for (final text in const [1.0, 1.3, 2.0]) {
        final why = '$dp x$text';
        tester.view.physicalSize = dp;
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = text;
        o.kept = null;
        chatGpt = o.make();
        late BuildContext home;
        await tester.pumpWidget(MaterialApp(key: UniqueKey(), home: Scaffold(body: Builder(builder: (c) {
          home = c;
          return const SingleChildScrollView(child: Column(children: [ChatGptSection(), AskGptText()]));
        }))));
        await tester.pumpAndSettle();
        expect(find.text('Continue with ChatGPT'), findsOneWidget, reason: why);
        expect(find.text('Sign in with ChatGPT'), findsOneWidget, reason: why);
        bigEnough(tester, why);

        o.kept = signedIn;
        chatGpt = o.make();
        o.events = [
          jsonEncode({'type': 'response.output_text.delta', 'delta': 'PICK P2 WEAR B1 F1 T99 BECAUSE ₹1 only and it goes with everything you have\nPICK P1'}),
          jsonEncode({'type': 'response.completed'}),
        ];
        final added = <Product>[];
        openGptPick(home, want: want, finds: finds, closet: closet, openLink: opened.add, onAdd: added.add);
        await tester.pumpAndSettle();
        expect(find.textContaining('I want: white linen shirt. At most ₹1500.'), findsOneWidget, reason: why);
        bigEnough(tester, why);
        o.asked.clear();
        await tester.ensureVisible(find.text('Send to ChatGPT'));
        await tester.pumpAndSettle();
        expect(o.asked, isEmpty, reason: 'nothing goes before the tap');
        final shown = tester.widget<Text>(find.textContaining('I want: white linen shirt. At most ₹1500.')).data;
        await tester.tap(find.text('Send to ChatGPT'));
        await tester.pump();
        expect(find.text('ChatGPT is choosing'), findsOneWidget, reason: why);
        // a stream's end needs the real clock
        for (var i = 0; i < 20 && find.text('ChatGPT is choosing').evaluate().isNotEmpty; i++) {
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
          await tester.pump();
        }
        await tester.pumpAndSettle();
        expect(((o.asked.single['input']! as List).single as Map)['content'], shown, reason: 'what was read is what went');
        expect(find.text('ChatGPT’s pick'), findsOneWidget, reason: why);
        expect(find.text('Myntra · ₹1,001'), findsOneWidget, reason: '$why: Ambara’s price');
        expect(find.textContaining('Wear with ${closet[kBottom]!.first.name}'), findsOneWidget, reason: why);
        expect(find.textContaining('T99'), findsOneWidget, reason: why);
        bigEnough(tester, why);
        await tester.ensureVisible(find.text('View on store').first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('View on store').first);
        expect('${opened.last}', 'https://www.myntra.com/x/2/buy');
        await tester.ensureVisible(find.text('Add in the wardrobe').first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Add in the wardrobe').first);
        await tester.pumpAndSettle();
        expect(added.single.url, 'https://www.myntra.com/x/2/buy');
        expect(find.text('ChatGPT’s pick'), findsNothing, reason: '$why: the sheet is closed first');
        expect(tester.takeException(), isNull, reason: why);
      }
    }
  });
}
