// Settings → Shopping: Shopping on or off, the stores Ambara reads (tier A always, each tier B one a switch with
// its terms note) and the ones that only open in the browser (docs/shopping/DESIGN.md §6). Kept in wants.json.
import 'package:flutter/material.dart';

import 'account.dart' show StoreItem;
import 'account_flow.dart';
import 'shop.dart';
import 'shop_results.dart' show storeName;

/// What each tier B store's switch says (PRD S5).
String termsNote(String store) =>
    '$store’s terms don’t allow apps to read it automatically. Ambara would read it only when you search, re-check your wants, '
    'or add a piece from one of its links. On at your own risk.';

/// A section for the Settings sheet; every change is written to wants.json at once.
class ShopSettingsSection extends StatefulWidget {
  const ShopSettingsSection({super.key, required this.engine, this.onStore});

  final ShopEngine engine;

  /// Adds an item off a store account's page; null: no accounts here.
  final Future<bool> Function(StoreItem)? onStore;

  @override
  State<ShopSettingsSection> createState() => _ShopSettingsSectionState();
}

class _ShopSettingsSectionState extends State<ShopSettingsSection> {
  ShopData get _d => widget.engine.data;

  void _set(VoidCallback change) {
    setState(change);
    widget.engine.save().catchError((Object _) {});
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme, on = _d.on ?? kTierB;
    final small = TextStyle(fontSize: 13, height: 1.4, color: cs.onSurfaceVariant);
    final body = TextStyle(fontSize: 15, color: cs.onSurface);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      Semantics(header: true, child: Text('Shopping', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: cs.onSurfaceVariant))),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text('Shopping', style: body),
        subtitle: Text('Your words and price go to the stores switched on here when you search. Nothing about your closet does.', style: small),
        value: _d.shopping,
        onChanged: (v) => _set(() => _d.shopping = v),
      ),
      const SizedBox(height: 4),
      Text('Stores Ambara reads', style: body),
      const SizedBox(height: 2),
      Text('${[for (final s in kReadStores) if (s.startsWith('shopify:')) storeName(s)].join(', ')}: Shopify’s own store search, always read', style: small),
      for (final s in kTierB)
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          isThreeLine: true,
          title: Text(storeName(s), style: body),
          subtitle: Text(
              '${termsNote(storeName(s))}${s == 'myntra' ? ' With it: ${kAtMyntra.keys.map(storeName).join(', ')}, searched at Myntra.' : ''}',
              style: small),
          value: on.contains(s),
          onChanged: _d.shopping ? (v) => _set(() => _d.on = v ? {...on, s} : ({...on}..remove(s))) : null,
        ),
      const SizedBox(height: 4),
      Text('Only when you open their page: ${kLinkStores.map(storeName).join(', ')}', style: small),
      if (widget.onStore case final add? when _d.shopping) StoreAccounts(engine: widget.engine, onAdd: add),
    ]);
  }
}
