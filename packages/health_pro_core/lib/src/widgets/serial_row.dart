import 'package:flutter/material.dart';

import '../theme/brand.dart';
import 'motion.dart';
import 'pos_list.dart';

// Every list numbers its rows from 1, counting on across pages, in the order
// shown. A phone has no room for the numbers: its rows start with what they show.

/// A list's row with its serial number before it, where the row is [from] wide
/// or more. In a table ([inTable]) it stands under [SerialHeading], in
/// the room [PosTable.rowPadding] leaves, so the whole line lights up and opens.
class SerialRow extends StatefulWidget {
  /// The width from which a list shows its numbers, as the data grid does.
  static const from = 480.0;

  /// Its place in the list, from 1.
  final int serial;
  final bool inTable;
  final Widget child;

  const SerialRow({super.key, required this.serial, required this.child, this.inTable = false});

  @override
  State<SerialRow> createState() => _SerialRowState();
}

class _SerialRowState extends State<SerialRow> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final number = SerialBadge(serial: widget.serial, lit: _hover);
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: widget.inTable
          ? Stack(children: [
              widget.child,
              Positioned(left: SerialHeading.inset, top: 0, bottom: 0, width: SerialHeading.width, child: IgnorePointer(child: number)),
            ])
          : LayoutBuilder(
              builder: (context, c) => c.maxWidth < SerialRow.from
                  ? widget.child
                  : Row(children: [const SizedBox(width: 8), SizedBox(width: 44, child: number), Expanded(child: widget.child)]),
            ),
    );
  }
}

/// 'Sl. No.' over a table's serial numbers, centred over them.
class SerialHeading extends StatelessWidget {
  /// Where the numbers stand in a back-office table: from its edge, and how wide.
  static const inset = 6.0;
  static const width = 60.0;

  const SerialHeading({super.key});

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Serial number',
        excludeSemantics: true,
        child: const Center(heightFactor: 1, child: PosColumnName('Sl. No.')),
      );
}

/// A row's serial number: plain and quiet in the light theme (in a tile it
/// looked like a button), in a small rounded tile in the dark; taking the
/// brand's colour, in its tile, while the mouse is over its row, so a row is
/// easy to follow across a wide table.
class SerialBadge extends StatelessWidget {
  final int serial;
  final bool lit;

  const SerialBadge({super.key, required this.serial, this.lit = false});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final tint = brand.highlight;
    return Center(
      child: AnimatedContainer(
        duration: Motion.hover,
        curve: Motion.ease,
        constraints: const BoxConstraints(minWidth: 30, minHeight: 28),
        padding: const EdgeInsets.symmetric(horizontal: 7),
        decoration: BoxDecoration(
          color: lit ? tint.withValues(alpha: 0.12) : (brand.isLight ? Colors.transparent : brand.subtle),
          borderRadius: BorderRadius.circular(9),
          border: Border.all(
              color: lit
                  ? tint.withValues(alpha: 0.4)
                  : (brand.isLight ? Colors.transparent : brand.fieldBorder.withValues(alpha: 0.7))),
        ),
        // Sized to the number, at least the tile's square, and centred in it.
        child: Align(
          widthFactor: 1,
          heightFactor: 1,
          child: AnimatedDefaultTextStyle(
            duration: Motion.hover,
            style: TextStyle(
              fontFamily: brandFont,
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
              height: 1,
              color: lit ? tint : (brand.isLight ? brand.muted : brand.body),
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
            child: Text('$serial', maxLines: 1),
          ),
        ),
      ),
    );
  }
}
