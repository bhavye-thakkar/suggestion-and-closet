// Settings → Shopping → Your store accounts (docs/shopping S19, ADR in NOTES.md): the note before the first time, the
// store in its own sealed browser (StoreBrowserActivity.kt), and what came off a page after "Add from this page", with
// ticks: pieces built as from a pasted link, or Wants. Ambara never sees the sign-in; nothing is read without the tap.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'account.dart';
import 'nav.dart' show BackSheet;
import 'shop.dart';

const _stores = MethodChannel('closet/stores');

/// The stores whose box is on this phone (opened and not forgotten since); null: no store browser here (not Android).
Future<Set<String>?> storeBoxes() async {
  try {
    return {...?await _stores.invokeListMethod<String>('boxes')};
  } catch (_) {
    return null;
  }
}

/// [a]'s browser, at [url]: what the page gave and where it was, after "Add from this page" ([browse]: "Show these in
/// Ambara", a page of search results); null: closed.
Future<(String items, String url)?> openStore(StoreAccount a, String url, {bool browse = false}) async {
  final m = await _stores.invokeMapMethod<String, Object?>('open', {...a.toJson(), 'start': url, 'browse': browse});
  return switch (m) { {'items': final String items, 'url': final String at} => (items, at), _ => null };
}

/// The note before [a]'s first opening ([boxes]: the ones opened already); false when the owner left it.
Future<bool> mayOpen(BuildContext context, StoreAccount a, Set<String> boxes, {bool browse = false}) async =>
    boxes.contains(a.store) ||
    await showModalBottomSheet<bool>(
            context: context, isScrollControlled: true, useSafeArea: true, builder: (_) => BackSheet(child: StoreNote(store: a.name, browse: browse))) ==
        true;

/// The section at the end of Settings → Shopping; nothing where there is no store browser.
class StoreAccounts extends StatefulWidget {
  const StoreAccounts({super.key, required this.engine, required this.onAdd});

  final ShopEngine engine;

  /// Builds a piece from an item, as from a pasted link; false when the owner left it.
  final Future<bool> Function(StoreItem) onAdd;

  @override
  State<StoreAccounts> createState() => _StoreAccountsState();
}

class _StoreAccountsState extends State<StoreAccounts> {
  Set<String>? _boxes;

  @override
  void initState() {
    super.initState();
    _look();
  }

  Future<void> _look() async {
    final b = await storeBoxes();
    if (mounted) setState(() => _boxes = b);
  }

  Future<void> _open(StoreAccount a) async {
    final nav = Navigator.of(context), messenger = ScaffoldMessenger.of(context);
    if (!await mayOpen(context, a, _boxes!)) return;
    var url = a.start;
    try {
      while (true) {
        final page = await openStore(a, url);
        await _look();
        if (page == null || !mounted) return;
        url = page.$2;
        final back = await nav.push<bool>(
            MaterialPageRoute(builder: (_) => StoreItemsPage(account: a, items: itemsFrom(a, page.$1), url: url, engine: widget.engine, onAdd: widget.onAdd)));
        if (back != true || !mounted) return;
      }
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('${a.name} didn’t open here: ${e is PlatformException ? e.message : e}')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final boxes = _boxes, cs = Theme.of(context).colorScheme;
    if (boxes == null) return const SizedBox.shrink();
    final small = TextStyle(fontSize: 13, height: 1.4, color: cs.onSurfaceVariant), body = TextStyle(fontSize: 15, color: cs.onSurface);
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Semantics(header: true, child: Text('Your store accounts', style: body)),
        const SizedBox(height: 2),
        Text('Sign in to a store yourself, and add what you bought or saved there.', style: small),
        for (final a in kStoreAccounts)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(a.name, style: body),
                  Text(boxes.contains(a.store) ? 'A sign-in stays on this phone until you tap Sign out and forget there.' : 'Not opened yet.', style: small),
                ]),
              ),
              const SizedBox(width: 10),
              OutlinedButton(
                onPressed: () => _open(a),
                style: OutlinedButton.styleFrom(foregroundColor: cs.onSurface, minimumSize: const Size(0, 48), shape: const StadiumBorder()),
                child: Text(boxes.contains(a.store) ? 'Open' : 'Sign in', semanticsLabel: boxes.contains(a.store) ? 'Open ${a.name}' : 'Sign in to ${a.name}'),
              ),
            ]),
          ),
      ]),
    );
  }
}

/// What the owner reads before a store's browser opens for the first time.
class StoreNote extends StatelessWidget {
  const StoreNote({super.key, required this.store, this.browse = false});

  final String store;

  /// Opened for a want's search, not for an account.
  final bool browse;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme, text = TextStyle(fontSize: 15, height: 1.45, color: cs.onSurface);
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 24 + MediaQuery.viewPaddingOf(context).bottom),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Text('Before you open $store', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600, letterSpacing: -0.4, color: cs.onSurface)),
        for (final s in [
          if (browse)
            '$store opens here on its own page, with your words. You don’t need to sign in: View on store opens your browser or its app, where you buy.'
          else
            'You sign in to $store yourself, on its own page. Use the phone code or your password: Google sign-in doesn’t work in an app’s browser. Ambara never sees your password or code.',
          'Ambara reads a page only when you tap ${browse ? 'Show these in Ambara' : 'Add from this page'}, and only the items on it. Never your address, phone or payment details.',
          '$store’s terms forbid automatic reading, and it may ${browse ? 'block this phone or suspend an account you sign in to' : 'suspend your account for it'}. This is at your own risk.',
          browse
              ? 'What the page keeps on this phone, and a sign-in if you make one, stays until you tap Sign out and forget. It isn’t in your export or the phone’s backup.'
              : 'You stay signed in on this phone until you tap Sign out and forget. It isn’t in your export or the phone’s backup.',
        ]) ...[const SizedBox(height: 12), Text(s, style: text)],
        const SizedBox(height: 20),
        Wrap(spacing: 10, runSpacing: 10, children: [
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: FilledButton.styleFrom(backgroundColor: cs.onSurface, foregroundColor: cs.surface, minimumSize: const Size(0, 48), shape: const StadiumBorder()),
            child: const Text('Continue'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            style: TextButton.styleFrom(foregroundColor: cs.onSurface, minimumSize: const Size(48, 48)),
            child: const Text('Not now'),
          ),
        ]),
      ]),
    );
  }
}

/// "Found 6 items": the ones ticked become pieces, one after another, or Wants. Leaves with true for "Back to Myntra".
class StoreItemsPage extends StatefulWidget {
  const StoreItemsPage({super.key, required this.account, required this.items, required this.url, required this.engine, required this.onAdd});

  final StoreAccount account;
  final List<StoreItem> items;

  /// The page they were on: a wishlist's offers Add to Wants first.
  final String url;
  final ShopEngine engine;
  final Future<bool> Function(StoreItem) onAdd;

  @override
  State<StoreItemsPage> createState() => _StoreItemsPageState();
}

class _StoreItemsPageState extends State<StoreItemsPage> {
  late final _left = [...widget.items];
  final _ticked = <StoreItem>{};
  bool _busy = false;

  bool get _wishes => RegExp('wish', caseSensitive: false).hasMatch(Uri.tryParse(widget.url)?.path ?? '');

  Future<void> _pieces() async {
    setState(() => _busy = true);
    var all = true;
    try {
      for (final i in _left.where(_ticked.contains).toList()) {
        if (!await widget.onAdd(i)) {
          all = false; // left: the rest stay ticked
          break;
        }
        if (!mounted) return;
        setState(() {
          _ticked.remove(i);
          _left.remove(i);
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    // every one was added: to the Wardrobe, where they hang
    if (all && mounted) Navigator.of(context).popUntil((r) => r.isFirst);
  }

  Future<void> _wants() async {
    final messenger = ScaffoldMessenger.of(context), list = _left.where(_ticked.contains).toList();
    setState(() => _busy = true);
    try {
      final at = widget.engine.now().microsecondsSinceEpoch;
      for (final (n, i) in list.indexed) {
        await widget.engine.keep(wantFrom(i, 'w${at + n}'));
      }
      messenger.showSnackBar(SnackBar(content: Text(list.length == 1 ? 'Added to your wants' : '${list.length} added to your wants')));
      if (mounted) setState(() => _left.removeWhere(_ticked.remove));
    } catch (_) {
      messenger.showSnackBar(const SnackBar(content: Text('Could not save your wants. Please try again.')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme, n = _ticked.length, on = n > 0 && !_busy;
    final small = TextStyle(fontSize: 13, height: 1.4, color: cs.onSurfaceVariant);
    Widget button(String label, VoidCallback go, {required bool first}) => first
        ? FilledButton(
            onPressed: on ? go : null,
            style: FilledButton.styleFrom(backgroundColor: cs.onSurface, foregroundColor: cs.surface, minimumSize: const Size(0, 48), shape: const StadiumBorder()),
            child: Text(label))
        : OutlinedButton(
            onPressed: on ? go : null,
            style: OutlinedButton.styleFrom(foregroundColor: cs.onSurface, minimumSize: const Size(0, 48), shape: const StadiumBorder()),
            child: Text(label));
    final actions = [
      button(n == 0 ? 'Add pieces' : 'Add $n ${n == 1 ? 'piece' : 'pieces'}', _pieces, first: !_wishes),
      button('Add to Wants', _wants, first: _wishes),
    ];
    return Scaffold(
      appBar: AppBar(
          leading: const BackButton(),
          titleSpacing: 0,
          centerTitle: true,
          title: Text('From ${widget.account.name}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600))),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 28), children: [
              Text(
                  widget.items.isEmpty
                      ? 'No items found on this page. Open your Orders or Wishlist, or share a screenshot of the order instead.'
                      : 'Found ${widget.items.length} ${widget.items.length == 1 ? 'item' : 'items'}',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: cs.onSurface)),
              if (_left.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text('Tick the ones to add. Each is made and hung by itself; one that needs a hand opens first.', style: small),
                const SizedBox(height: 8),
                for (final i in _left)
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    activeColor: cs.onSurface,
                    checkColor: cs.surface,
                    value: _ticked.contains(i),
                    onChanged: _busy ? null : (v) => setState(() => v == true ? _ticked.add(i) : _ticked.remove(i)),
                    // no picture: the store would be asked for each one; the item's page is, when it is added
                    title: Text(i.product.name, style: TextStyle(fontSize: 15, color: cs.onSurface)),
                    subtitle: Text(
                        [
                          if (i.product.brand != null) i.product.brand!,
                          if (i.size != null) 'Size ${i.size}',
                          if (i.priced) rupees(i.product.price),
                          if (i.arriving) 'On its way' else if (i.status != null) '${i.status![0].toUpperCase()}${i.status!.substring(1)}',
                          if (i.date != null) i.date!,
                        ].join(' · '),
                        style: small),
                  ),
              ],
              const SizedBox(height: 16),
              Wrap(spacing: 10, runSpacing: 10, children: [
                if (_left.isNotEmpty) ...(_wishes ? actions.reversed : actions),
                TextButton(
                  onPressed: _busy ? null : () => Navigator.of(context).pop(true),
                  style: TextButton.styleFrom(foregroundColor: cs.onSurface, minimumSize: const Size(48, 48)),
                  child: Text('Back to ${widget.account.name}'),
                ),
              ]),
            ]),
          ),
        ),
      ),
    );
  }
}
