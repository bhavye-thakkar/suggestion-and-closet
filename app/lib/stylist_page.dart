// Stylist: what to wear next. Tomorrow's weather, the look for it and why, ready to be planned.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'day.dart';
import 'garment.dart';
import 'nav.dart';
import 'outfit.dart';
import 'sky.dart';
import 'stylist.dart';
import 'today.dart';
import 'weather.dart';

/// The sky Stylist stands on: tomorrow's, by day.
(Sky, SkyLook) skyTomorrow(DayModel day) {
  final sky = day.weatherOn(day.tomorrow)?.sky ?? Sky.cloudy;
  return (sky, skyLook(sky, true));
}

class StylistPage extends StatelessWidget {
  const StylistPage({super.key, required this.day, required this.closet, required this.onAdd, required this.onSettings, this.onStyle});

  final DayModel day;
  final Closet closet;
  final void Function([String? category]) onAdd;
  final VoidCallback onSettings;

  /// Opens what the Stylist learnt of the owner's taste (and its quiz).
  final VoidCallback? onStyle;

  @override
  Widget build(BuildContext context) {
    final (sky, tone) = skyTomorrow(day);
    final ink = tone.ink, dark = tone.dark, when = day.tomorrow;
    final look = day.lookFor(when, closet), planned = day.chosen(when);
    void Function()? change(String slot) => planned ? null : () => day.swap(when, slot, closet);

    Widget card(Widget child) => LiquidGlass(
          dark: dark,
          blur: false,
          shape: BorderRadius.circular(24),
          child: Padding(padding: const EdgeInsets.all(16), child: child),
        );

    final header = Row(children: [
      GlassBack(dark: dark), // the ⋯ button's width, so the title stays centred
      Expanded(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Semantics(
            header: true,
            child: Text('Wear next', textAlign: TextAlign.center, style: TextStyle(fontSize: 18, height: 1.25, fontWeight: FontWeight.w600, color: ink)),
          ),
          WeatherLine(day: day, ink: ink, on: when),
        ]),
      ),
      DayMenu(
        day: day,
        dark: dark,
        onSettings: onSettings,
        extra: [if (onStyle case final open?) GlassItem('Your style', icon: const Icon(Icons.auto_awesome_outlined, size: 20), onTap: open)],
      ),
    ]);

    final title = Text(
      'Tomorrow, ${weekday(when)} ${when.day} ${kMonths[when.month - 1]}',
      style: TextStyle(fontSize: 22, height: 1.2, fontWeight: FontWeight.w700, letterSpacing: -0.4, color: ink),
    );

    // always these five, in this order, whatever the idea
    final rows = [
      for (final slot in kSlots) _SlotRow(slot: slot, piece: look[slot], ink: ink, settled: planned, onTap: change(slot), onAdd: () => onAdd(slot)),
    ];

    final why = LiquidGlass(
      dark: dark,
      blur: false,
      shape: BorderRadius.circular(24),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Why this', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: ink)),
          const SizedBox(height: 5),
          for (final line in day.why(when, closet))
            Padding(
              padding: const EdgeInsets.only(bottom: 3),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Padding(
                  padding: const EdgeInsets.only(top: 7),
                  child: Container(width: 4, height: 4, decoration: BoxDecoration(shape: BoxShape.circle, color: ink.withValues(alpha: 0.6))),
                ),
                const SizedBox(width: 9),
                Expanded(child: Text(line, style: TextStyle(fontSize: 13.5, height: 1.3, letterSpacing: 0, color: ink.withValues(alpha: 0.88)))),
              ]),
            ),
        ]),
      ),
    );
    // one height for every idea, so nothing around it moves; a longer list scrolls inside
    final whyHeight = 44 + MediaQuery.textScalerOf(context).scale(106);

    Widget button(String text, IconData icon, VoidCallback? onTap, {bool solid = false}) {
      final c = solid ? (dark ? const Color(0xFF0A0A0A) : Colors.white) : ink;
      return GlassButton(
        label: text,
        onTap: onTap,
        dark: dark,
        tint: solid ? ink : null,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, mainAxisSize: MainAxisSize.min, children: [
              Icon(icon, size: 19, color: c),
              const SizedBox(width: 8),
              Flexible(child: Text(text, textAlign: TextAlign.center, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: c))),
            ]),
          ),
        ),
      );
    }

    final buttons = planned
        ? button('Planned for tomorrow. Change it', Icons.check_circle_outline_rounded, () => day.unchoose(when))
        : Row(children: [
            Expanded(child: button('Another idea', Icons.auto_awesome_outlined, (closet[kTop]?.length ?? 0) < 2 ? null : () => day.another(when))),
            const SizedBox(width: 10),
            Expanded(
              child: button(
                'Wear tomorrow',
                Icons.event_available_outlined,
                look.isEmpty
                    ? null
                    : () {
                        HapticFeedback.mediumImpact();
                        day.choose(when, closet);
                      },
                solid: true,
              ),
            ),
          ]);

    final lookCard = LiquidGlass(
      dark: dark,
      blur: false,
      shape: BorderRadius.circular(24),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
        child: LayoutBuilder(
          builder: (context, box) => Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SizedBox(
              width: math.min(box.maxWidth * 0.46, box.maxHeight * kFigureAspect),
              child: OutfitFigure(look: look, onTap: planned ? null : (slot) => day.swap(when, slot, closet)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: box.maxHeight),
                  child: Column(mainAxisAlignment: MainAxisAlignment.spaceEvenly, crossAxisAlignment: CrossAxisAlignment.stretch, children: rows),
                ),
              ),
            ),
          ]),
        ),
      ),
    );

    final body = look.isEmpty
        ? [
            card(Column(children: [
              Text('Add a few pieces and the Stylist has something to work with.',
                  textAlign: TextAlign.center, style: TextStyle(fontSize: 15, height: 1.4, color: ink)),
              const SizedBox(height: 12),
              button('Add a piece', Icons.add_rounded, () => onAdd()),
            ])),
          ]
        : MediaQuery.sizeOf(context).width >= 840
            ? [
                Expanded(
                  child: CustomSingleChildLayout(
                    delegate: const AtLeast(_minCard),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Expanded(child: lookCard),
                      const SizedBox(width: 14),
                      SizedBox(
                          width: 330,
                          child: Column(children: [buttons, const SizedBox(height: 12), Expanded(child: SizedBox(width: double.infinity, child: why))])),
                    ]),
                  ),
                ),
              ]
            : [
                Expanded(child: CustomSingleChildLayout(delegate: const AtLeast(_minCard), child: lookCard)),
                const SizedBox(height: 12),
                buttons,
                const SizedBox(height: 12),
                SizedBox(height: whyHeight, child: why),
              ];

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: barStyle(dark),
      child: Stack(children: [
        Positioned.fill(child: SkyView(sky: sky, day: true)),
        SafeArea(
          bottom: false,
          // Fills the screen exactly; a short one (or large text) scrolls instead.
          child: CustomScrollView(slivers: [
            SliverFillRemaining(
              hasScrollBody: false,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 960),
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(16, 10, 16, barReserve(context) + 2),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      header,
                      const SizedBox(height: 12),
                      title,
                      const SizedBox(height: 10),
                      ...body,
                    ]),
                  ),
                ),
              ),
            ),
          ]),
        ),
      ]),
    );
  }
}

/// The least height the look's card is shown at.
const _minCard = 300.0;

/// One of the five lines of a look: its place, its picture and its name. An empty place offers to fill it.
class _SlotRow extends StatelessWidget {
  const _SlotRow({required this.slot, required this.piece, required this.ink, required this.settled, required this.onTap, required this.onAdd});

  final String slot;
  final RailGarment? piece;
  final Color ink;

  /// Planned: nothing can be changed.
  final bool settled;
  final VoidCallback? onTap;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final g = piece;
    return Press(
      label: g == null ? 'Add ${kSlotNames[slot]}' : (settled ? '${kSlotTitles[slot]}: ${g.name}' : '${g.name}. Change ${kSlotNames[slot]}'),
      onTap: g == null ? onAdd : onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 50),
        child: Row(children: [
          SizedBox(
            width: 40,
            height: 44,
            child: g == null
                ? Icon(Icons.add_rounded, size: 20, color: ink.withValues(alpha: 0.6))
                : ClipRect(child: WornPhoto(g, fit: slot == kWatch ? BoxFit.cover : BoxFit.contain)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(kSlotTitles[slot]!,
                  style: TextStyle(fontSize: 11, height: 1.2, fontWeight: FontWeight.w600, letterSpacing: 0, color: ink.withValues(alpha: 0.62))),
              Text(
                g?.name ?? 'None yet',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 13.5, height: 1.25, fontWeight: FontWeight.w500, letterSpacing: 0, color: ink),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}
