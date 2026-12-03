// Settings: the weather's city and units, and taking all your data out of the phone or putting it in.
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'backup.dart';
import 'chatgpt_sheet.dart' show ChatGptSection;
import 'city_sheet.dart';
import 'closet_store.dart';
import 'day.dart';
import 'files.dart';
import 'marks.dart';
import 'nav.dart' show BackSheet;
import 'account.dart' show StoreItem;
import 'shop.dart' show ShopEngine, Want;
import 'shop_settings.dart';
import 'stylist.dart' show Closet;
import 'weather.dart';

Future<void> openSettings(BuildContext context,
        {required DayModel day,
        required Closet Function() closet,
        required Future<void> Function(Backup file, {required bool replace}) onImport,
        ShopEngine? shop,
        Future<bool> Function(StoreItem)? onStore}) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => BackSheet(child: _Settings(day: day, closet: closet, onImport: onImport, shop: shop, onStore: onStore)),
    );

class _Settings extends StatefulWidget {
  const _Settings({required this.day, required this.closet, required this.onImport, this.shop, this.onStore});

  final DayModel day;

  /// Settings → Shopping (docs/shopping); none in tests that don't give one.
  final ShopEngine? shop;

  /// Adds an item off a store account's page (account_flow.dart).
  final Future<bool> Function(StoreItem)? onStore;

  /// The closet as it is now.
  final Closet Function() closet;
  final Future<void> Function(Backup file, {required bool replace}) onImport;

  @override
  State<_Settings> createState() => _SettingsState();
}

class _SettingsState extends State<_Settings> {
  int _photos = 0;
  bool _busy = false;
  String _note = '';
  Backup? _file;

  @override
  void initState() {
    super.initState();
    savedPhotos().then((l) {
      if (mounted) setState(() => _photos = l.length);
    }, onError: (Object _) {});
  }

  List<Want> get _wants => widget.shop?.data.wants ?? const [];

  String get _mine => countWords(
        pieces: widget.closet().values.expand((l) => l).length,
        photos: _photos,
        looks: widget.day.looks.length,
        wants: _wants.length,
      );

  /// Runs [work], showing that it runs, and puts what went wrong into words.
  Future<void> _run(String doing, Future<String> Function() work) async {
    setState(() {
      _busy = true;
      _note = doing;
    });
    var note = '';
    try {
      note = await work();
    } on FormatException catch (e) {
      note = e.message;
    } on PlatformException catch (e) {
      note = e.message ?? 'Could not use that file.';
    } catch (_) {
      note = 'That did not work. Please try again.';
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _note = note;
    });
  }

  Future<void> _export() => _run('Getting your data ready…', () async {
        final bytes = await makeBackup(widget.closet(), widget.day.data, taste: widget.day.taste, wants: _wants);
        final saved = await saveFile('closet-${dayKey(widget.day.today)}.json', bytes);
        return saved ? 'Exported $_mine.' : '';
      });

  Future<void> _open() => _run('Reading…', () async {
        final bytes = await openFile();
        if (bytes == null) return '';
        final file = await readBackupFile(bytes); // checked as before, off the screen's thread
        if (mounted) setState(() => _file = file);
        return '';
      });

  Future<void> _bring({required bool replace}) => _run('Importing…', () async {
        await widget.onImport(_file!, replace: replace);
        if (mounted && ModalRoute.of(context)?.isCurrent == true) Navigator.of(context).pop(); // not the page below, when it was swiped away
        return '';
      });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme, day = widget.day;
    Widget head(String s) => Semantics(header: true, child: Text(s, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: cs.onSurfaceVariant)));
    final small = TextStyle(fontSize: 13, height: 1.4, color: cs.onSurfaceVariant);
    final solid =
        FilledButton.styleFrom(backgroundColor: cs.onSurface, foregroundColor: cs.surface, minimumSize: const Size(0, 48), shape: const StadiumBorder());
    final line = OutlinedButton.styleFrom(foregroundColor: cs.onSurface, minimumSize: const Size(0, 48), shape: const StadiumBorder());

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 24 + MediaQuery.viewPaddingOf(context).bottom),
      child: ListenableBuilder(
        listenable: day,
        builder: (context, _) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Text('Settings', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600, letterSpacing: -0.4, color: cs.onSurface)),
          const SizedBox(height: 16),
          head('Weather'),
          const SizedBox(height: 4),
          Row(children: [
            Expanded(child: Text(day.place?.name ?? 'No city yet', style: TextStyle(fontSize: 15, color: cs.onSurface))),
            const SizedBox(width: 10),
            OutlinedButton(onPressed: () => askForCity(context, day), style: line, child: Text(day.place == null ? 'Set your city' : 'Change city')),
          ]),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: Text('Temperature', style: TextStyle(fontSize: 15, color: cs.onSurface))),
            SegmentedButton<bool>(
              showSelectedIcon: false,
              segments: const [ButtonSegment(value: false, label: Text('°C')), ButtonSegment(value: true, label: Text('°F'))],
              selected: {day.fahrenheit},
              onSelectionChanged: (_) => day.toggleUnits(),
              style: SegmentedButton.styleFrom(
                foregroundColor: cs.onSurface,
                selectedBackgroundColor: cs.onSurface,
                selectedForegroundColor: cs.surface,
                minimumSize: const Size(56, 44),
              ),
            ),
          ]),
          const SizedBox(height: 22),
          head('Your data'),
          const SizedBox(height: 6),
          Text('$_mine.', style: TextStyle(fontSize: 15, color: cs.onSurface)),
          const SizedBox(height: 4),
          Text('Kept on this phone only. Export makes one file with everything, photos too. Import it here or on the website.', style: small),
          const SizedBox(height: 14),
          if (_file case final f?)
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(18), border: Border.all(color: cs.onSurface.withValues(alpha: 0.16))),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text('The file has ${countBackup(f)}.', style: TextStyle(fontSize: 15, color: cs.onSurface)),
                const SizedBox(height: 12),
                FilledButton(onPressed: _busy ? null : () => _bring(replace: false), style: solid, child: const Text('Add to mine')),
                const SizedBox(height: 8),
                OutlinedButton(onPressed: _busy ? null : () => _bring(replace: true), style: line, child: const Text('Replace mine')),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: _busy ? null : () => setState(() => _file = null),
                  style: TextButton.styleFrom(foregroundColor: cs.onSurface, minimumSize: const Size(0, 48)),
                  child: const Text('Cancel'),
                ),
                Text('Add keeps everything you have. Replace swaps it for the file, but your wants stay. You can undo either right after.', style: small),
              ]),
            )
          else
            Row(children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: _busy ? null : _export,
                  style: solid,
                  icon: const Icon(Icons.file_download_outlined, size: 19),
                  label: const Text('Export data', textAlign: TextAlign.center),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _busy ? null : _open,
                  style: line,
                  icon: const Icon(Icons.file_upload_outlined, size: 19),
                  label: const Text('Import data', textAlign: TextAlign.center),
                ),
              ),
            ]),
          if (_note.isNotEmpty) ...[
            const SizedBox(height: 12),
            Semantics(liveRegion: true, child: Text(_note, style: small)),
          ],
          if (widget.shop case final shop?) ...[const SizedBox(height: 22), ShopSettingsSection(engine: shop, onStore: widget.onStore)],
          if (widget.shop != null) ...const [SizedBox(height: 22), ChatGptSection()],
          if (kMarks || (kDebugMode && debugMarks)) ...const [SizedBox(height: 22), MarksSetting()],
        ]),
      ),
    );
  }
}
