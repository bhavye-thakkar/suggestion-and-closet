// Where the weather is read: your location, or a city you search for.
import 'dart:async';

import 'package:flutter/material.dart';

import 'day.dart';
import 'weather.dart';

Future<void> askForCity(BuildContext context, DayModel day) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => _CitySheet(day: day),
    );

class _CitySheet extends StatefulWidget {
  const _CitySheet({required this.day});
  final DayModel day;

  @override
  State<_CitySheet> createState() => _CitySheetState();
}

class _CitySheetState extends State<_CitySheet> {
  final _text = TextEditingController();
  Timer? _wait;
  List<Place>? _found;
  String? _note;
  bool _busy = false;
  int _asked = 0;

  @override
  void dispose() {
    _wait?.cancel();
    _text.dispose();
    super.dispose();
  }

  void _typed(String _) {
    _wait?.cancel();
    _wait = Timer(const Duration(milliseconds: 450), _search);
  }

  Future<void> _search() async {
    _wait?.cancel();
    final text = _text.text.trim();
    if (text.length < 2) return;
    final ask = ++_asked;
    setState(() => _busy = true);
    List<Place>? found;
    String? note;
    try {
      found = await searchCity(text, widget.day.client);
      if (found.isEmpty) note = 'No city called “$text”.';
    } catch (_) {
      note = 'Could not search. Check the connection and try again.';
    }
    if (!mounted || ask != _asked) return;
    setState(() {
      _busy = false;
      _found = found;
      _note = note;
    });
  }

  Future<void> _here() async {
    setState(() => _busy = true);
    final problem = await widget.day.useMyLocation();
    if (!mounted) return;
    if (problem == null) return Navigator.of(context).pop();
    setState(() {
      _busy = false;
      _note = problem;
    });
  }

  void _pick(Place p) {
    widget.day.setPlace(p).ignore();
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Text('Your city', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600, letterSpacing: -0.4, color: cs.onSurface)),
          const SizedBox(height: 4),
          Text('Only for the weather. The service gets it to about a kilometre.', style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant)),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: _busy ? null : _here,
            icon: const Icon(Icons.my_location_rounded, size: 18),
            label: const Text('Use my location'),
            style: OutlinedButton.styleFrom(foregroundColor: cs.onSurface, minimumSize: const Size(0, 48), shape: const StadiumBorder()),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _text,
            onChanged: _typed,
            onSubmitted: (_) => _search(),
            textInputAction: TextInputAction.search,
            textCapitalization: TextCapitalization.words,
            decoration: InputDecoration(
              labelText: 'Search for a city',
              prefixIcon: const Icon(Icons.search_rounded),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
            ),
          ),
          if (_busy) const Padding(padding: EdgeInsets.only(top: 14), child: LinearProgressIndicator()),
          if (_note != null)
            Padding(
              padding: const EdgeInsets.only(top: 14),
              child: Semantics(liveRegion: true, child: Text(_note!, style: TextStyle(fontSize: 14, color: cs.onSurfaceVariant))),
            ),
          for (final p in _found ?? const <Place>[])
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.place_outlined),
              title: Text(p.name.split(',').first),
              subtitle: p.name.contains(',') ? Text(p.name.substring(p.name.indexOf(',') + 1).trim()) : null,
              onTap: () => _pick(p),
            ),
        ]),
      ),
    );
  }
}
