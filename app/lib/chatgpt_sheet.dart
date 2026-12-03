// ChatGPT's screens (docs/chatgpt/DESIGN.md): Settings → ChatGPT (continue, sign out, manage usage), and "Ask ChatGPT which
// one to buy" on a want's results: the exact message first, then a tap sends it, then its picks by code (suggest.dart) with
// Ambara's own names, prices and links. "Using ChatGPT plan · Manage usage" is said wherever the plan is used, as OpenAI asks.
import 'package:flutter/material.dart';

import 'chatgpt.dart';
import 'files.dart' show openLink;
import 'garment.dart';
import 'nav.dart' show BackSheet;
import 'outfit.dart' show WornPhoto;
import 'shop.dart';
import 'stylist.dart' show Closet;
import 'suggest.dart';
import 'weather.dart';

ButtonStyle _solid(ColorScheme cs) =>
    FilledButton.styleFrom(backgroundColor: cs.onSurface, foregroundColor: cs.surface, minimumSize: const Size(0, 48), shape: const StadiumBorder());
ButtonStyle _outline(ColorScheme cs) => OutlinedButton.styleFrom(foregroundColor: cs.onSurface, minimumSize: const Size(0, 48), shape: const StadiumBorder());
ButtonStyle _plain(ColorScheme cs) => TextButton.styleFrom(foregroundColor: cs.onSurface, minimumSize: const Size(48, 48));
TextStyle _small(ColorScheme cs) => TextStyle(fontSize: 13, height: 1.4, color: cs.onSurfaceVariant);

Widget _usage(BuildContext context, {bool first = false}) {
  final cs = Theme.of(context).colorScheme;
  void go() => openLink(kGptUsage);
  return first
      ? FilledButton(onPressed: go, style: _solid(cs), child: const Text('Manage usage'))
      : TextButton(onPressed: go, style: _plain(cs), child: const Text('Manage usage'));
}

/// What went wrong, and the one thing to do about a limit.
Widget _problem(BuildContext context, GptError e) {
  final cs = Theme.of(context).colorScheme;
  return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    Semantics(liveRegion: true, child: Text(e.words, style: TextStyle(fontSize: 14, height: 1.4, fontWeight: FontWeight.w600, color: cs.onSurface))),
    if (e.usage) ...[const SizedBox(height: 8), _usage(context, first: true)],
  ]);
}

/// Until he is signed in, the way to it says that (as on the website).
String _askOrSignIn() => chatGpt.on ? 'Ask ChatGPT which one to buy' : 'Sign in with ChatGPT';

/// What the button on a want's results says.
class AskGptText extends StatelessWidget {
  const AskGptText({super.key});

  @override
  Widget build(BuildContext context) {
    chatGpt.load(); // read once; it tells when it came
    return ListenableBuilder(listenable: chatGpt, builder: (_, __) => Text(_askOrSignIn(), textAlign: TextAlign.center));
  }
}

/// Not signed in, on its way, or signed in: what there is to say and tap.
class GptSignIn extends StatelessWidget {
  const GptSignIn({super.key});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme, body = TextStyle(fontSize: 15, height: 1.35, color: cs.onSurface), small = _small(cs);
    const gap = SizedBox(height: 8);
    return ListenableBuilder(
      listenable: chatGpt,
      builder: (context, _) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        if (chatGpt.busy) ...[
          Semantics(liveRegion: true, child: Text('Finish in your browser', style: body)),
          const SizedBox(height: 4),
          Text('Sign in on OpenAI’s own page and allow Ambara. If it says your plan can’t continue, Ambara can’t change that: OpenAI names Go, Plus, Pro and Business.',
              style: small),
          gap,
          OutlinedButton(onPressed: chatGpt.cancel, style: _outline(cs), child: const Text('Stop')),
        ] else if (chatGpt.on) ...[
          if (!chatGpt.told) ...[
            Text('You’re using your ChatGPT plan', style: body.copyWith(fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            Text('What you ask in Ambara uses your ChatGPT plan. Manage usage in your ChatGPT settings.', style: small),
            gap,
            FilledButton(onPressed: () => chatGpt.tell().ignore(), style: _solid(cs), child: const Text('Got it')),
            gap,
          ],
          Text(chatGpt.email ?? 'Signed in', style: body),
          Wrap(spacing: 8, children: [
            _usage(context),
            TextButton(onPressed: () => chatGpt.signOut().ignore(), style: _plain(cs), child: const Text('Sign out')),
          ]),
        ] else ...[
          Text('Use your ChatGPT plan', style: body),
          const SizedBox(height: 4),
          Text(
              'ChatGPT can pick from what the stores have. You sign in on OpenAI’s own page, and your plan pays, not Ambara. '
              'Only words go, after you read them: what you want, the finds, and your clothes’ names and colours. Never pictures or your place. '
              'ChatGPT may keep them and learn from them, unless you turn that off in its Data controls. For people over 18.',
              style: small),
          gap,
          FilledButton(onPressed: chatGpt.signIn, style: _solid(cs), child: const Text('Continue with ChatGPT')),
          if (chatGpt.known)
            TextButton(onPressed: () => chatGpt.signIn(another: true), style: _plain(cs), child: const Text('Use another ChatGPT account')),
        ],
        if (chatGpt.problem case final e?) ...[gap, _problem(context, e)],
      ]),
    );
  }
}

/// A section for the Settings sheet.
class ChatGptSection extends StatefulWidget {
  const ChatGptSection({super.key});

  @override
  State<ChatGptSection> createState() => _ChatGptSectionState();
}

class _ChatGptSectionState extends State<ChatGptSection> {
  @override
  void initState() {
    super.initState();
    chatGpt.load();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      Semantics(header: true, child: Text('ChatGPT', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: cs.onSurfaceVariant))),
      const SizedBox(height: 6),
      const GptSignIn(),
    ]);
  }
}

/// What the message says: the first 20 of [finds] whose price is known, and what can be worn of [closet] on [day].
(Brief, List<Product>) briefFor(Want w, List<Product> finds, Closet closet, DayWeather? day) {
  final some = [for (final p in finds) if (p.price > 0) p].take(20).toList();
  return (
    Brief(
      want: w.words,
      maxPrice: w.maxPrice,
      size: w.size,
      day: day == null ? null : dayWords(day),
      finds: [for (final p in some) (name: p.name, brand: p.brand, store: soldAt(p.store), price: p.price, colour: readLook(p).colour ?? p.colour)],
      closet: wearable(closet, day),
    ),
    some
  );
}

Future<void> openGptPick(BuildContext context,
        {required Want want, required List<Product> finds, required Closet closet, DayWeather? day, required ValueChanged<Uri> openLink, ValueChanged<Product>? onAdd}) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => BackSheet(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.86),
          child: _Pick(want: want, finds: finds, closet: closet, day: day, openLink: openLink, onAdd: onAdd),
        ),
      ),
    );

class _Pick extends StatefulWidget {
  const _Pick({required this.want, required this.finds, required this.closet, required this.day, required this.openLink, this.onAdd});

  final Want want;
  final List<Product> finds;
  final Closet closet;
  final DayWeather? day;
  final ValueChanged<Uri> openLink;

  /// "Add in the wardrobe" on a pick: made and hung as a bought find is (the sheet is closed first). None: no button.
  final ValueChanged<Product>? onAdd;

  @override
  State<_Pick> createState() => _PickState();
}

class _PickState extends State<_Pick> {
  late final (Brief, List<Product>) _b = briefFor(widget.want, widget.finds, widget.closet, widget.day);
  late final String? _text = draft(_b.$1);
  bool _asking = false;
  Suggestion? _said;
  GptError? _error;

  @override
  void initState() {
    super.initState();
    chatGpt.load();
  }

  /// What was read is what goes: [_text] is made once, and shown and sent as it is.
  Future<void> _send() async {
    setState(() {
      _asking = true;
      _error = null;
      _said = null;
    });
    Suggestion? said;
    GptError? error;
    try {
      said = readAnswer(await chatGpt.ask(_text!), _b.$1);
      if (said.picks.isEmpty && said.none == null) throw const GptError('ChatGPT’s answer couldn’t be used. Ask again.');
    } on GptError catch (e) {
      said = null;
      error = e;
    }
    if (!mounted) return;
    setState(() {
      _asking = false;
      _said = said;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme, small = _small(cs), text = _text, said = _said;
    const gap = SizedBox(height: 12);
    return ListenableBuilder(
      listenable: chatGpt,
      builder: (context, _) => SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 24 + MediaQuery.viewPaddingOf(context).bottom),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Semantics(
              header: true,
              child: Text(said == null ? _askOrSignIn() : 'ChatGPT’s pick',
                  textAlign: TextAlign.center, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: cs.onSurface))),
          gap,
          if (text == null)
            Text('There is nothing to choose from yet.', textAlign: TextAlign.center, style: small)
          else if (!chatGpt.on)
            const GptSignIn()
          else ...[
            if (said != null)
              ..._answer(context, said)
            else if (_asking)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 32),
                child: Semantics(
                  liveRegion: true,
                  child: Column(children: [
                    SizedBox.square(dimension: 24, child: CircularProgressIndicator(strokeWidth: 2.5, color: cs.onSurface)),
                    gap,
                    Text('ChatGPT is choosing', style: small),
                  ]),
                ),
              )
            else ...[
              Text('This is all that goes to ChatGPT. Words only.', textAlign: TextAlign.center, style: small),
              gap,
              Container(
                constraints: const BoxConstraints(maxHeight: 320),
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(18), border: Border.all(color: cs.onSurface.withValues(alpha: 0.16))),
                child: SingleChildScrollView(padding: const EdgeInsets.all(14), child: Text(text, style: small.copyWith(color: cs.onSurface))),
              ),
              if (_error case final e?) ...[gap, _problem(context, e)],
              gap,
              FilledButton(onPressed: _send, style: _solid(cs), child: Text(_error == null ? 'Send to ChatGPT' : 'Send again')),
            ],
            Wrap(alignment: WrapAlignment.center, crossAxisAlignment: WrapCrossAlignment.center, children: [Text('Using ChatGPT plan', style: small), _usage(context)]),
          ],
        ]),
      ),
    );
  }

  List<Widget> _answer(BuildContext context, Suggestion said) {
    final cs = Theme.of(context).colorScheme, small = _small(cs), body = TextStyle(fontSize: 15, height: 1.35, color: cs.onSurface);
    final mine = {for (final l in widget.closet.values) for (final g in l) g.id: g};
    return [
      if (said.none case final why?) ...[
        Text('ChatGPT wouldn’t buy any of these.', textAlign: TextAlign.center, style: body.copyWith(fontWeight: FontWeight.w600)),
        if (why.isNotEmpty) Text(why, textAlign: TextAlign.center, style: small),
      ],
      for (final (i, p) in said.picks.indexed) _card(context, _b.$2[p.find], p, [for (final id in p.wear) if (mine[id] case final g?) g], i > 0),
      if (said.ignored.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text('Left out, as Ambara has no such thing: ${said.ignored.take(5).join(', ')}', textAlign: TextAlign.center, style: small),
        ),
      const SizedBox(height: 12),
      OutlinedButton(onPressed: () => setState(() => _said = null), style: _outline(cs), child: const Text('Ask again')),
    ];
  }

  Widget _card(BuildContext context, Product p, Pick pick, List<RailGarment> wear, bool line) {
    final cs = Theme.of(context).colorScheme, small = _small(cs), px = MediaQuery.devicePixelRatioOf(context);
    final none = Icon(Icons.checkroom_outlined, color: cs.onSurfaceVariant);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 16),
      decoration: line ? BoxDecoration(border: Border(top: BorderSide(color: cs.onSurface.withValues(alpha: 0.1)))) : null,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Container(
              width: 72,
              height: 96,
              color: cs.onSurface.withValues(alpha: 0.05),
              alignment: Alignment.center,
              child: p.image == null
                  ? none
                  : Image.network(p.image!,
                      width: 72, height: 96, fit: BoxFit.cover, cacheWidth: (72 * px).round(), excludeFromSemantics: true, errorBuilder: (_, __, ___) => none),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(p.name, style: TextStyle(fontSize: 15, height: 1.35, fontWeight: FontWeight.w600, color: cs.onSurface)),
              Text('${soldAt(p.store)} · ${rupees(p.price)}', style: small.copyWith(color: cs.onSurface)),
              if (pick.why.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text('“${pick.why}”', style: small)),
            ]),
          ),
        ]),
        if (wear.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Row(children: [
              for (final g in wear.take(3)) SizedBox(width: 32, height: 36, child: WornPhoto(g, cacheWidth: (32 * px).round())),
              const SizedBox(width: 8),
              Expanded(child: Text('Wear with ${wear.map((g) => g.name).join(', ')}', style: small.copyWith(color: cs.onSurface))),
            ]),
          ),
        const SizedBox(height: 10),
        OutlinedButton(onPressed: () => widget.openLink(Uri.parse(p.url)), style: _outline(cs), child: const Text('View on store')),
        if (widget.onAdd case final add?) ...[
          const SizedBox(height: 8),
          FilledButton(
              onPressed: () {
                Navigator.pop(context);
                add(p);
              },
              style: _solid(cs),
              child: const Text('Add in the wardrobe')),
        ],
      ]),
    );
  }
}
