// Sign in with ChatGPT, "use your ChatGPT plan" (docs/chatgpt/TRD.md §4; tried on the PC first by chatgpt-test.mjs). The
// owner signs in on OpenAI's own page in the browser, which comes back to 127.0.0.1 here; Ambara then asks OpenAI itself and
// the owner's plan pays. No key and no server of ours. The sign-in stays on this phone, under a key of the Android Keystore
// and outside backups and the export (Secret.kt), and is never logged. Only words are sent, after a tap, never in the
// background. Follows developers.openai.com/siwc/token-sharing-open-source (read 2 Dec 2026).
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'files.dart' show openSignIn, readSecret, toFront, writeSecret;

const _issuer = 'https://auth.openai.com', _api = 'https://api.openai.com/v1';
const _authorize = '$_issuer/api/accounts/authorize', _token = '$_issuer/api/accounts/oauth/token', _revoke = '$_issuer/api/accounts/oauth/revoke';
const _keys = '$_issuer/.well-known/jwks.json';

/// The permission that lets the plan pay; a sign-in without it is only a name.
const _need = 'chatgpt.tokens.use.direct';

/// Where the owner sees and limits what Ambara uses.
final kGptUsage = Uri.parse('https://chatgpt.com/settings/usage');

/// What went wrong, in words for the screen. [usage]: a limit, so "Manage usage" comes first.
class GptError implements Exception {
  const GptError(this.words, {this.usage = false});
  final String words;
  final bool usage;
  @override
  String toString() => words;
}

/// OpenAI's refusals in words, by its code, else by the HTTP status.
GptError gptError(int status, String? code) => switch (code) {
      'subscription_sharing_user_not_eligible' =>
        const GptError('This ChatGPT plan can’t be used in other apps. OpenAI names Go, Plus, Pro and Business.'),
      'subscription_sharing_usage_limit_exceeded' =>
        const GptError('Usage limit reached. Review your plan or Ambara’s limit in ChatGPT’s settings.', usage: true),
      'subscription_sharing_usage_unavailable' || 'subscription_sharing_user_unavailable' => const GptError('ChatGPT isn’t answering right now. Try again later.'),
      'subscription_sharing_invalid_user' => const GptError('ChatGPT didn’t accept the sign-in. Sign out, then continue with ChatGPT again.'),
      _ => GptError(switch (status) {
          401 => 'ChatGPT didn’t accept the sign-in. Sign out, then continue with ChatGPT again.',
          403 => 'OpenAI doesn’t allow this here${code == null ? '' : ' ($code)'}.',
          429 => 'Too many questions just now. Try again later.',
          >= 500 => 'ChatGPT isn’t answering right now. Try again later.',
          _ => 'ChatGPT couldn’t answer${code == null ? '' : ' ($code)'}.',
        }),
    };

const _offline = GptError('No connection to OpenAI. Try again.');

String _b64(List<int> b) => base64Url.encode(b).replaceAll('=', '');
List<int> _un64(String s) => base64Url.decode(base64Url.normalize(s));
BigInt _big(List<int> b) => b.fold(BigInt.zero, (n, x) => (n << 8) | BigInt.from(x));

/// Is [sig] the RS256 signature of [signed] by the JWKS key [jwk]? (RSASSA-PKCS1-v1_5 with SHA-256; the only one OpenAI's
/// sign-in uses, per its openid-configuration.)
bool rs256(String signed, List<int> sig, Map<String, Object?> jwk) {
  final n = _big(_un64(jwk['n']! as String)), e = _big(_un64(jwk['e']! as String)), k = (n.bitLength + 7) ~/ 8;
  final s = _big(sig);
  if (n.bitLength < 2048 || sig.length != k || s >= n) return false;
  final want = '0001${'ff' * (k - 54)}003031300d060960864801650304020105000420${sha256.convert(ascii.encode(signed))}';
  return s.modPow(e, n).toRadixString(16).padLeft(k * 2, '0') == want;
}

// ponytail: one ChatGPT account at a time; a list of registrations when the owner asks for a second
class ChatGpt extends ChangeNotifier {
  ChatGpt({http.Client? client, this.read = readSecret, this.write = writeSecret, this.open = openSignIn, this.front = toFront, this.now = DateTime.now})
      : _http = client ?? http.Client();

  final http.Client _http;

  /// The kept sign-in: {host, client, sub, email, plan, id, access, refresh, until, told}. After signing out only host,
  /// client and sub stay (not secret: this phone's id and the one OpenAI gave Ambara), so the next sign-in isn't a new app.
  final Future<String?> Function() read;
  final Future<void> Function(String) write;

  /// Opens OpenAI's page in the browser; false when there is none. [front]: brings Ambara back over it.
  final Future<bool> Function(Uri) open;
  final Future<void> Function() front;
  final DateTime Function() now;

  Map<String, Object?> _r = {};
  Future<void>? _loaded;
  Completer<Map<String, String>>? _waiting;

  /// On OpenAI's page, or finishing its answer.
  bool busy = false;

  /// Why the last sign-in or sign-out didn't work out; null when it did.
  GptError? problem;

  bool get on => _r['access'] != null;
  String? get email => _r['email'] as String?;

  /// Has Ambara an id from an earlier sign-in, so that "another account" means something?
  bool get known => _r['client'] != null;

  /// "You’re using your ChatGPT plan" is said once (OpenAI's guidelines).
  bool get told => _r['told'] == true;
  Future<void> tell() => _keep({..._r, 'told': true});

  Future<void> load() => _loaded ??= () async {
        try {
          final j = jsonDecode(await read() ?? '{}');
          if (j is Map<String, Object?>) _r = j;
        } catch (_) {} // unreadable: signed out
        notifyListeners();
      }();

  Future<void> _keep(Map<String, Object?> r) async {
    _r = r;
    await write(jsonEncode(r));
    notifyListeners();
  }

  static String _random(int bytes) {
    final r = Random.secure();
    return _b64([for (var i = 0; i < bytes; i++) r.nextInt(256)]);
  }

  static String _uuid() {
    final r = Random.secure(), b = [for (var i = 0; i < 16; i++) r.nextInt(256)];
    b[6] = b[6] & 0x0f | 0x40;
    b[8] = b[8] & 0x3f | 0x80;
    final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
    return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
  }

  /// Never throws: what went wrong is in [problem]. [another]: a different ChatGPT account, so Ambara registers afresh.
  Future<void> signIn({bool another = false}) async {
    if (busy) return;
    busy = true;
    problem = null;
    notifyListeners();
    try {
      await load();
      if (another) await _keep({'host': _r['host']});
      await _signIn();
    } on GptError catch (e) {
      problem = e;
    } on TimeoutException {
      problem = _offline;
    } on http.ClientException {
      problem = _offline;
    } on SocketException {
      problem = _offline;
    } catch (_) {
      problem = const GptError('The sign-in didn’t work. Try again.');
    }
    busy = false;
    notifyListeners();
  }

  /// Stops waiting for the browser.
  void cancel() {
    if (_waiting case final w? when !w.isCompleted) w.completeError(const GptError('Sign-in stopped.'));
  }

  Future<void> _signIn({bool again = false}) async {
    if (_r['host'] == null) await _keep({..._r, 'host': 'urn:uuid:${_uuid()}'});
    final saved = _r['client'] as String?, state = _random(24), nonce = _random(24), verifier = _random(48);
    final back = _waiting = Completer();
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final uri = 'http://127.0.0.1:${server.port}/auth/callback';
    server.listen((q) {
      final u = q.uri, ours = q.method == 'GET' && u.path == '/auth/callback' && u.queryParameters['state'] == state;
      q.response
        ..statusCode = ours ? 200 : 404
        ..headers.contentType = ContentType.html
        ..headers.set('Cache-Control', 'no-store')
        ..persistentConnection = false
        ..write(ours ? '<meta name="viewport" content="width=device-width"><p style="font:18px sans-serif;margin:40px 24px">Done here. Go back to Ambara.</p>' : '')
        ..close().ignore();
      if (ours && !back.isCompleted) back.complete(u.queryParameters);
    }, onError: (Object _) {});
    final Map<String, String> got;
    try {
      final page = Uri.parse(_authorize).replace(queryParameters: {
        'client_id': saved ?? 'dynamic_agent_client',
        if (saved == null) 'agent_name_hint': 'Ambara',
        'ext_agent_host_id': _r['host']! as String,
        'response_type': 'code',
        'redirect_uri': uri,
        'scope': 'openid profile email offline_access resource.invoke $_need',
        'resource': _api,
        'state': state,
        'nonce': nonce,
        'code_challenge_method': 'S256',
        'code_challenge': _b64(sha256.convert(ascii.encode(verifier)).bytes),
        if (_r['id'] case final String id) 'id_token_hint': id,
        if (saved != null && _r['plan'] == false) 'prompt': 'consent', // signed in before without letting the plan be used
      });
      if (!await open(page)) throw const GptError('No browser to sign in with.');
      got = await back.future.timeout(const Duration(minutes: 5), onTimeout: () => throw const GptError('No answer from the browser in 5 minutes. Try again.'));
    } finally {
      _waiting = null;
      // the browser still reads the page that says "Done"
      Timer(const Duration(seconds: 2), () => server.close(force: true).ignore());
    }
    try {
      if (got['error'] case final e?) {
        throw GptError(e == 'access_denied' ? 'ChatGPT wasn’t allowed, or this plan can’t be used in other apps.' : 'OpenAI refused the sign-in (${_code({'error': e}) ?? 'no reason'}).');
      }
      final given = got['client_id'], id = saved ?? given;
      if (id == null || id == 'dynamic_agent_client' || (given != null && given != id)) throw const GptError('OpenAI’s answer didn’t fit this sign-in. Try again.');
      if (saved == null) await _keep({..._r, 'client': id}); // before the exchange: a refused code is answered with this id, not a second app
      final (status, t) = await _post(_token, {
        'grant_type': 'authorization_code',
        'client_id': id,
        'code': got['code'] ?? '',
        'code_verifier': verifier,
        'redirect_uri': uri,
        'resource': _api,
      });
      // OpenAI's guide: discard the code and sign in afresh with the issued id; once, never a loop
      if (t['error'] == 'invalid_grant' && !again) return await _signIn(again: true);
      final access = t['access_token'], jwt = t['id_token'];
      if (status != 200 || access is! String || jwt is! String) throw GptError('OpenAI refused the sign-in (${_code(t) ?? status}).');
      final Map<String, Object?> who;
      try {
        who = await _who(jwt, id, nonce);
        if (_r['sub'] != null && _r['sub'] != who['sub']) throw const GptError('That is another ChatGPT account. Tap “Use another ChatGPT account”.');
      } catch (_) {
        await _end(t['refresh_token'], id); // not ours to keep
        rethrow;
      }
      final plan = '${t['scope']}'.split(' ').contains(_need);
      if (!plan) {
        await _end(t['refresh_token'], id);
        await _keep({..._r, 'client': id, 'sub': who['sub'], 'plan': false});
        throw const GptError('You signed in, but using your ChatGPT plan wasn’t allowed. Continue again and allow it.');
      }
      await _keep({..._r, 'client': id, 'sub': who['sub'], 'email': who['email'], 'id': jwt, 'plan': true, ..._tokens(t)});
    } finally {
      if (!again) front().ignore();
    }
  }

  Map<String, Object?> _tokens(Map<String, Object?> t) => {
        'access': t['access_token'],
        'refresh': t['refresh_token'] ?? _r['refresh'],
        'until': now().add(Duration(seconds: t['expires_in'] is num ? (t['expires_in']! as num).toInt() : 3600)).millisecondsSinceEpoch,
      };

  /// What the ID token [jwt] says of the person, after its checks: signature, issuer, audience, time and nonce.
  Future<Map<String, Object?>> _who(String jwt, String client, String nonce) async {
    const bad = GptError('OpenAI’s answer didn’t pass its checks. Nothing was kept.');
    final p = jwt.split('.');
    if (p.length != 3) throw bad;
    final r = await _http.get(Uri.parse(_keys)).timeout(const Duration(seconds: 30));
    final Map<String, Object?> head, body, key;
    try {
      head = jsonDecode(utf8.decode(_un64(p[0]))) as Map<String, Object?>;
      body = jsonDecode(utf8.decode(_un64(p[1]))) as Map<String, Object?>;
      key = ((jsonDecode(r.body) as Map)['keys'] as List).cast<Map<String, Object?>>().firstWhere((k) => k['kid'] == head['kid']);
      if (head['alg'] != 'RS256' || key['kty'] != 'RSA' || !rs256('${p[0]}.${p[1]}', _un64(p[2]), key)) throw bad;
    } catch (_) {
      throw bad;
    }
    final aud = body['aud'], exp = body['exp'];
    final fits = body['iss'] == _issuer && (aud == client || (aud is List && aud.contains(client))) && body['nonce'] == nonce && body['sub'] is String;
    // five minutes for a phone whose clock is off
    if (!fits || exp is! num || exp * 1000 < now().subtract(const Duration(minutes: 5)).millisecondsSinceEpoch) throw bad;
    return body;
  }

  Future<(int, Map<String, Object?>)> _post(String to, Map<String, String> form) async {
    final r = await _http.post(Uri.parse(to), body: form).timeout(const Duration(seconds: 30));
    return (r.statusCode, _json(r.body));
  }

  static Map<String, Object?> _json(String s) {
    try {
      final j = jsonDecode(s);
      return j is Map<String, Object?> ? j : const {};
    } catch (_) {
      return const {};
    }
  }

  /// OpenAI's code for what went wrong: {error: "invalid_grant"} or {error: {code: …}}; never its free text.
  static String? _code(Map<String, Object?> j) {
    final e = j['error'], c = e is Map ? e['code'] : e;
    return c is String && RegExp(r'^\w{1,60}$').hasMatch(c) ? c : null;
  }

  /// Ends the session at OpenAI; false when it didn't say so.
  Future<bool> _end(Object? refresh, String client) async {
    if (refresh is! String) return true;
    try {
      return (await _post(_revoke, {'token': refresh, 'token_type_hint': 'refresh_token', 'client_id': client})).$1 == 200;
    } catch (_) {
      return false;
    }
  }

  /// The tokens are gone from this phone whatever OpenAI answers; if it doesn't, [problem] says where to disconnect.
  Future<void> signOut() async {
    final refresh = _r['refresh'], client = _r['client'];
    await _out();
    problem = await _end(refresh, '$client') ? null : const GptError('Signed out on this phone. OpenAI didn’t confirm it: remove Ambara in ChatGPT’s settings too.');
    notifyListeners();
  }

  Future<void> _out() {
    _models = null;
    return _keep({for (final k in const ['host', 'client', 'sub', 'told']) if (_r[k] != null) k: _r[k]});
  }

  Future<String>? _renewing;

  /// A token that still works, renewed shortly before it ends; one renewal at a time, as its key changes with each.
  Future<String> _access({bool renew = false}) async {
    final t = _r['access'], until = _r['until'];
    if (t is! String) throw const GptError('Continue with ChatGPT first.');
    if (!renew && until is int && now().millisecondsSinceEpoch < until - 120000) return t;
    return _renewing ??= () async {
      try {
        final (status, j) = await _post(_token, {'grant_type': 'refresh_token', 'client_id': '${_r['client']}', 'refresh_token': '${_r['refresh']}', 'resource': _api});
        if (status == 200 && j['access_token'] is String) {
          if (_r['access'] != t) {
            await _end(j['refresh_token'], '${_r['client']}'); // signed out meanwhile: this one ends too
            throw const GptError('Continue with ChatGPT first.');
          }
          await _keep({..._r, ..._tokens(j)});
          return j['access_token']! as String;
        }
        if (const {'invalid_grant', 'invalid_refresh_token', 'token_expired', 'refresh_token_expired', 'refresh_token_invalidated', 'refresh_token_reused'}.contains(_code(j))) {
          await _out();
          throw const GptError('Your ChatGPT sign-in has ended. Continue with ChatGPT again.');
        }
        throw gptError(status, _code(j));
      } finally {
        _renewing = null;
      }
    }();
  }

  List<String>? _models;

  /// The smallest model the plan lists (it uses the least of the allowance), else its first.
  Future<String> _model(String token) async {
    if (_models == null) {
      final r = await _http.get(Uri.parse('$_api/models'), headers: {'authorization': 'Bearer $token'}).timeout(const Duration(seconds: 30));
      final j = _json(r.body);
      if (r.statusCode != 200) throw gptError(r.statusCode, _code(j));
      final all = j['models'];
      _models = [for (final m in all is List ? all : const []) if (m is Map && m['visibility'] == 'list' && m['slug'] is String) m['slug'] as String];
    }
    final all = _models!;
    if (all.isEmpty) throw const GptError('Your ChatGPT plan lists no model Ambara can use.');
    return all.firstWhere((m) => RegExp('luna|mini|nano').hasMatch(m), orElse: () => all.first);
  }

  /// [text] to ChatGPT, as it is; its whole answer. Throws a [GptError].
  Future<String> ask(String text) async {
    await load();
    try {
      try {
        return await _ask(text, await _access());
      } on _Refused catch (_) {
        return await _ask(text, await _access(renew: true)); // an old token: renewed once
      }
    } on _Refused catch (_) {
      throw gptError(401, null);
    } on GptError {
      rethrow;
    } catch (_) {
      throw _offline; // cut off, no network, too slow; its text is never shown or logged
    }
  }

  Future<String> _ask(String text, String token) async {
    final q = http.Request('POST', Uri.parse('$_api/responses'))
      ..headers.addAll({'authorization': 'Bearer $token', 'content-type': 'application/json'})
      ..body = jsonEncode({
        'model': await _model(token),
        'store': false,
        'stream': true,
        'input': [
          {'role': 'user', 'content': text}
        ],
      });
    final r = await _http.send(q).timeout(const Duration(seconds: 60));
    if (r.statusCode != 200) {
      final code = _code(_json(await r.stream.bytesToString().timeout(const Duration(seconds: 30))));
      if (r.statusCode == 401) throw const _Refused();
      throw gptError(r.statusCode, code);
    }
    final said = StringBuffer();
    await for (final l in r.stream.transform(utf8.decoder).transform(const LineSplitter()).timeout(const Duration(seconds: 90))) {
      if (!l.startsWith('data:')) continue;
      final e = _json(l.substring(5));
      switch (e['type']) {
        case 'response.output_text.delta':
          said.write(e['delta']);
          if (said.length > 20000) throw const GptError('ChatGPT’s answer was too long. Ask again.');
        case 'response.completed':
          return '$said';
        case 'response.failed' || 'response.incomplete' || 'error':
          final inner = e['response'];
          throw gptError(0, _code(inner is Map<String, Object?> ? inner : e) ?? (e['code'] is String ? e['code']! as String : null));
      }
    }
    throw const GptError('ChatGPT’s answer was cut off. Ask again.');
  }
}

class _Refused implements Exception {
  const _Refused();
}

/// The app's one; a test puts its own here.
ChatGpt chatGpt = ChatGpt();
