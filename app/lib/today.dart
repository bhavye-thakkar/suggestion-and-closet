// Today: the look for today's weather on today's sky. Tap a piece to change it, the sparkles beside Share for
// another idea, "Wear this today" to settle it.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import 'city_sheet.dart';
import 'day.dart';
import 'nav.dart';
import 'outfit.dart';
import 'sky.dart';
import 'stylist.dart';
import 'weather.dart';

/// The sky over a page, and whether its text is light.
(Sky, bool, SkyLook) skyNow(DayModel day) {
  final f = day.forecast, hour = day.today.hour;
  final (sky, light) = f == null ? (Sky.cloudy, hour >= 6 && hour < 19) : (skyOf(f.code), f.isDay);
  return (sky, light, skyLook(sky, light));
}

class TodayPage extends StatelessWidget {
  const TodayPage({super.key, required this.day, required this.closet, required this.onAdd, required this.onSettings, this.onWash});

  final DayModel day;
  final Closet closet;
  final void Function([String? category]) onAdd;
  final VoidCallback onSettings;

  /// Shows what is in the wash (when that is why there is nothing to wear).
  final VoidCallback? onWash;

  @override
  Widget build(BuildContext context) {
    final (sky, light, tone) = skyNow(day);
    final now = day.today, look = day.lookFor(now, closet), chosen = day.chosen(now);
    final ink = tone.ink, dark = tone.dark;

    final header = Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
      child: Row(children: [
        GlassBack(dark: dark),
        Expanded(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Semantics(
              header: true,
              child: Text('Today’s wear', textAlign: TextAlign.center, style: TextStyle(fontSize: 18, height: 1.25, fontWeight: FontWeight.w600, color: ink)),
            ),
            WeatherLine(day: day, ink: ink),
          ]),
        ),
        DayMenu(
          day: day,
          dark: dark,
          onSettings: onSettings,
          extra: [
            if (chosen) GlassItem('Change today’s look', icon: const Icon(Icons.undo_rounded, size: 20), onTap: () => day.unchoose(now)),
          ],
        ),
      ]),
    );

    final empty = look[kTop] == null && look[kBottom] == null;
    final figure = Stack(alignment: Alignment.center, children: [
      Positioned.fill(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          child: DayHeadline(now, ink: ink, words: empty ? 'YOUR\nFIRST\nLOOK' : null),
        ),
      ),
      if (empty)
        _Empty(
          onAdd: onAdd,
          ink: ink,
          dark: dark,
          washing: [...?closet[kTop], ...?closet[kBottom]].any((g) => g.status == 'washing') ? onWash : null,
          away: [...?closet[kTop], ...?closet[kBottom]].isNotEmpty,
        )
      else
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
          child: OutfitFigure(look: look, dark: dark, onTap: chosen ? null : (slot) => day.swap(now, slot, closet), onAdd: onAdd),
        ),
    ]);

    final pill = _LookPill(
      chosen: chosen,
      dark: dark,
      ink: ink,
      why: _short(day.why(now, closet)),
      onTap: look.isEmpty || chosen
          ? null
          : () {
              HapticFeedback.mediumImpact();
              day.choose(now, closet);
            },
    );

    // beside Share, as on Stylist it is beside "Wear tomorrow": the header's left is the way back (ADR-30)
    final another = GlassButton(
      label: 'Another idea',
      onTap: chosen || (closet[kTop]?.length ?? 0) < 2 ? null : () => day.another(now),
      dark: dark,
      child: SizedBox.square(dimension: 48, child: Icon(Icons.auto_awesome_outlined, size: 22, color: ink.withValues(alpha: chosen ? 0.35 : 1))),
    );

    final share = Builder(
      builder: (context) => GlassButton(
        label: 'Share today’s look',
        onTap: look.isEmpty ? null : () => _share(context, look, sky, light),
        dark: dark,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 13),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.ios_share_rounded, size: 20, color: ink),
            const SizedBox(width: 10),
            Flexible(child: Text('Share today’s look', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: ink))),
          ]),
        ),
      ),
    );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: barStyle(dark),
      child: Stack(children: [
        Positioned.fill(child: SkyView(sky: sky, day: light)),
        SafeArea(
          bottom: false,
          // Fills the screen exactly; a short one (or large text) scrolls instead, the figure keeping _minFigure.
          child: CustomScrollView(slivers: [
            SliverFillRemaining(
              hasScrollBody: false,
              child: Column(children: [
                header,
                Expanded(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 560),
                    child: CustomSingleChildLayout(delegate: const AtLeast(_minFigure), child: figure),
                  ),
                ),
                Padding(padding: const EdgeInsets.symmetric(horizontal: 20), child: pill),
                const SizedBox(height: 12),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [Flexible(child: share), const SizedBox(width: 10), another]),
                ),
                SizedBox(height: barReserve(context) + 6),
              ]),
            ),
          ]),
        ),
      ]),
    );
  }

  Future<void> _share(BuildContext context, Look look, Sky sky, bool light) async {
    final messenger = ScaffoldMessenger.of(context), box = context.findRenderObject() as RenderBox?;
    final origin = box == null ? null : box.localToGlobal(Offset.zero) & box.size; // iPads open the sheet from here
    final w = day.forLastPlace ? null : day.weatherOn(day.today);
    final caption = '${weekday(day.today)}${w == null ? '' : ' · ${skyWord(w.code)}, ${day.deg(w.hi)}'}';
    try {
      final png = await lookPicture(context, look: look, day: day.today, sky: sky, isDay: light, caption: caption);
      await Share.shareXFiles(
        [XFile.fromData(png, name: 'todays-look.png', mimeType: 'image/png')],
        fileNameOverrides: const ['todays-look.png'], // or Android names it at random
        text: '$caption: ${lookInWords(look)}',
        sharePositionOrigin: origin,
      );
    } catch (e) {
      messenger.showSnackBar(const SnackBar(content: Text('Could not share the look.')));
    }
  }
}

/// The one reason the pill has room for: the rain when there is any, else how warm it is. Always one
/// line, so another idea never changes the pill's height.
String _short(List<String> why) => why.firstWhere((l) => l.contains('is likely'), orElse: () => why.first).split(RegExp(r'(?<=%\))')).first;

const _minFigure = 220.0;

class _Empty extends StatelessWidget {
  const _Empty({required this.onAdd, required this.ink, required this.dark, this.washing, this.away = false});

  final VoidCallback onAdd;
  final Color ink;

  /// [away]: there are clothes, but none can be worn (in the wash: [washing] shows it, else put away).
  final bool dark, away;
  final VoidCallback? washing;

  @override
  Widget build(BuildContext context) {
    final wash = washing;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 28),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        if (wash == null) Icon(Icons.checkroom, size: 54, color: ink.withValues(alpha: 0.85)),
        const SizedBox(height: 10),
        Text(wash != null ? 'Everything is in the wash.' : (away ? 'Everything is put away.' : 'Good outfits start here.'),
            textAlign: TextAlign.center, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: ink)),
        const SizedBox(height: 6),
        Text(
          wash != null
              ? 'Mark something clean and a look comes together.'
              : (away
                  ? 'Mark a top and a bottom available and a look comes together.'
                  : 'Add a few pieces you wear, at least a top and a bottom, and a look comes together.'),
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 14, height: 1.35, color: ink.withValues(alpha: 0.75)),
        ),
        const SizedBox(height: 14),
        GlassButton(
          label: wash == null ? 'Add your first piece' : 'See the wash',
          onTap: wash ?? onAdd,
          dark: dark,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(wash == null ? Icons.add_rounded : Icons.local_laundry_service_outlined, size: 20, color: ink),
              const SizedBox(width: 8),
              Text(wash == null ? 'Add your first piece' : 'See the wash', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: ink)),
            ]),
          ),
        ),
      ]),
    );
  }
}

/// "Wear this today" until it is chosen, then the note that it is.
class _LookPill extends StatelessWidget {
  const _LookPill({required this.chosen, required this.dark, required this.ink, required this.why, required this.onTap});

  final bool chosen, dark;
  final Color ink;
  final String why;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final title = chosen ? 'You selected this for today.' : 'Wear this today';
    final note = chosen ? 'Come back tomorrow for a new suggestion.' : why;
    return Semantics(
      liveRegion: true,
      child: GlassButton(
        label: '$title $note',
        onTap: onTap,
        dark: dark,
        radius: 34,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 66),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 11),
            child: Column(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
              Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(chosen ? Icons.check_circle_outline_rounded : Icons.circle_outlined, size: 20, color: ink),
                const SizedBox(width: 10),
                Flexible(child: Text(title, style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w600, color: ink))),
              ]),
              const SizedBox(height: 3),
              Text(note, textAlign: TextAlign.center, style: TextStyle(fontSize: 13, height: 1.3, color: ink.withValues(alpha: 0.72))),
            ]),
          ),
        ),
      ),
    );
  }
}

/// "Rain · 24° · 27° / 19° · Ahmedabad", or the way to get one.
class WeatherLine extends StatelessWidget {
  const WeatherLine({super.key, required this.day, required this.ink, this.on});

  final DayModel day;
  final Color ink;

  /// The day described; null = now.
  final DateTime? on;

  // One height in every state (two lines, or the 40 dp button), each line shrunk rather than wrapped: the
  // header, and the figure under it, stay put when the weather comes or the city changes.
  @override
  Widget build(BuildContext context) => ConstrainedBox(
        constraints: BoxConstraints(minHeight: math.max(40.0, MediaQuery.textScalerOf(context).scale(36))),
        child: Center(child: _line(context)),
      );

  Widget _line(BuildContext context) {
    final style = TextStyle(fontSize: 13, height: 1.35, fontWeight: FontWeight.w500, color: ink.withValues(alpha: 0.82));
    Widget one(Widget line) => MediaQuery.textScalerOf(context).scale(1) > 1 ? line : FittedBox(fit: BoxFit.scaleDown, child: line);
    final place = day.place, f = day.forLastPlace ? null : day.forecast, w = day.weatherOn(on ?? day.today);
    if (place == null) {
      return TextButton(
        onPressed: () => askForCity(context, day),
        style: TextButton.styleFrom(foregroundColor: ink, minimumSize: const Size(48, 40), tapTargetSize: MaterialTapTargetSize.shrinkWrap),
        child: one(Text('Set your city for the weather',
            textAlign: TextAlign.center, style: style.copyWith(decoration: TextDecoration.underline, decorationColor: ink))),
      );
    }
    if (f == null) {
      return day.loading
          ? one(Text('Getting the weather…', style: style))
          : TextButton(
              onPressed: () => day.refresh(force: true),
              style: TextButton.styleFrom(foregroundColor: ink, minimumSize: const Size(48, 40), tapTargetSize: MaterialTapTargetSize.shrinkWrap),
              child: one(Text('${day.error ?? 'No weather yet'}. Try again',
                  textAlign: TextAlign.center, style: style.copyWith(decoration: TextDecoration.underline, decorationColor: ink))),
            );
    }
    if (on != null && w == null) return one(Text('No forecast for that day yet', textAlign: TextAlign.center, style: style));
    final code = on == null ? f.code : w!.code;
    final parts = [
      skyWord(code),
      if (on == null) day.deg(f.temp),
      if (w != null) '${day.deg(w.hi)}\u00A0/\u00A0${day.deg(w.lo)}', // each part stays on one line
      if (w != null && w.rainChance > 0) '${w.rainChance}%\u00A0rain',
    ];
    return Column(mainAxisSize: MainAxisSize.min, children: [
      one(Text.rich(
        TextSpan(children: [
          WidgetSpan(alignment: PlaceholderAlignment.middle, child: Icon(skyIcon(code, day: on != null || f.isDay), size: 15, color: style.color)),
          TextSpan(text: ' ${parts.join(' · ')}'),
        ]),
        textAlign: TextAlign.center,
        style: style,
      )),
      Text(
        day.error != null ? '${place.name.split(',').first} · ${day.error!.toLowerCase()}' : place.name.split(',').first,
        textAlign: TextAlign.center,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: style.copyWith(fontSize: 12, color: ink.withValues(alpha: 0.65)),
      ),
    ]);
  }
}

/// The round ⋯ button: the weather, the settings, and what the page adds.
class DayMenu extends StatelessWidget {
  const DayMenu({super.key, required this.day, required this.dark, required this.onSettings, this.extra = const []});

  final DayModel day;
  final bool dark;
  final VoidCallback onSettings;
  final List<GlassItem> extra;

  @override
  Widget build(BuildContext context) {
    final ink = inkOn(dark);
    return GlassMenu(
      dark: dark,
      atEnd: true,
      width: math.min(264, MediaQuery.sizeOf(context).width - 56),
      items: [
        ...extra,
        if (day.place != null) GlassItem('Refresh weather', icon: const Icon(Icons.refresh_rounded, size: 20), onTap: () => day.refresh(force: true)),
        GlassItem('Settings', icon: const Icon(Icons.settings_outlined, size: 20), onTap: onSettings),
      ],
      builder: (context, menu) => GlassButton(
        label: 'More',
        onTap: () => menu.isOpen ? menu.close() : menu.open(),
        dark: dark,
        child: SizedBox.square(dimension: 48, child: Icon(Icons.more_horiz_rounded, size: 24, color: ink)),
      ),
    );
  }
}
