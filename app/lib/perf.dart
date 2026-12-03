// Measuring switches, only in `--dart-define=PERF=true` builds (main.dart prints frame timings there):
// `adb shell am start -S -n com.closet.closet_rail/.MainActivity --es perf glass,shadow` starts with those effects off.
// Switches: glass (the bar's backdrop blur), shadow (the rail's piece shadows), bake (live-blurred piece shadows as
// before, instead of baked ones), paneshadow (the glass panes' shadows), clouds (the sky's clouds), spinworker (the
// 360° drawn on the UI thread as before, instead of on its worker isolate), ground (the bar blurs the sky
// again instead of painting it), skybake (the still sky drawn live every frame).
import 'package:flutter/services.dart';

const kPerf = bool.fromEnvironment('PERF');
var _off = const <String>{};

/// False when a measuring run turned [effect] off.
bool perfOn(String effect) => !kPerf || !_off.contains(effect);

Future<void> readPerfSwitches() async {
  if (!kPerf) return;
  final s = await const MethodChannel('closet/files').invokeMethod<String>('perf').catchError((Object _) => null);
  _off = {...?s?.split(',')};
}
