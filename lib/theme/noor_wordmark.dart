import 'package:flutter/material.dart';

/// A compact Arabic wordmark using the bundled calligraphic font.
class NoorWordmark extends StatelessWidget {
  const NoorWordmark({super.key, this.size = 34, this.color});
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final ink = color ?? Theme.of(context).colorScheme.secondary;
    return Semantics(
      label: 'نُور',
      excludeSemantics: true,
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Transform.rotate(
          angle: 0.785398,
          child: Container(width: size * .13, height: size * .13,
            decoration: BoxDecoration(border: Border.all(color: ink, width: 1.1))),
        ),
        SizedBox(width: size * .12),
        Text('نُــــور', textDirection: TextDirection.rtl,
          style: TextStyle(fontFamily: 'AmiriQuran', fontSize: size,
            color: ink, fontWeight: FontWeight.normal, height: 1.65)),
        SizedBox(width: size * .12),
        Transform.rotate(
          angle: 0.785398,
          child: Container(width: size * .13, height: size * .13,
            decoration: BoxDecoration(border: Border.all(color: ink, width: 1.1))),
        ),
      ]),
    );
  }
}
