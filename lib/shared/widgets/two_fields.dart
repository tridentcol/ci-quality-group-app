import 'package:flutter/material.dart';

/// Dos campos lado a lado. Con letra grande no caben con sus etiquetas ("Canti…"),
/// así que se apilan uno sobre otro.
class TwoFields extends StatelessWidget {
  const TwoFields({super.key, required this.children});

  /// Exactamente dos `Expanded`.
  final List<Expanded> children;

  @override
  Widget build(BuildContext context) {
    final big = MediaQuery.textScalerOf(context).scale(14) > 16.5;
    if (!big) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [children[0], const SizedBox(width: 12), children[1]],
      );
    }
    return Column(
      children: [
        children[0].child,
        const SizedBox(height: 12),
        children[1].child,
      ],
    );
  }
}
