import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Cuántas columnas caben con tarjetas de al menos [minCardWidth]. En celular
/// siempre 1; en computador 2 o 3, para no dejar listas largas y angostas con
/// mucho vacío a los lados.
int adaptiveColumns(
  double width, {
  double minCardWidth = 380,
  double spacing = 12,
  int max = 3,
}) {
  final fit = ((width + spacing) / (minCardWidth + spacing)).floor();
  return math.min(math.max(fit, 1), max);
}

Widget _rowOfCards({
  required int row,
  required int columns,
  required int itemCount,
  required double spacing,
  required IndexedWidgetBuilder itemBuilder,
  required BuildContext context,
}) {
  final children = <Widget>[];
  for (var c = 0; c < columns; c++) {
    final index = row * columns + c;
    if (c > 0) children.add(SizedBox(width: spacing));
    children.add(
      Expanded(
        child: index < itemCount
            ? itemBuilder(context, index)
            : const SizedBox.shrink(),
      ),
    );
  }
  // Las tarjetas de una misma fila quedan del mismo alto.
  return IntrinsicHeight(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    ),
  );
}

/// Lista de tarjetas que pasa de 1 a 2 o 3 columnas según el ancho.
///
/// Con [header], esa cabecera (filtros, totales…) se desplaza junto con la
/// lista: con letra grande o pantalla chica una cabecera fija se comería la
/// pantalla. La cabecera trae su propio margen horizontal; [padding] aplica
/// solo a las tarjetas.
class AdaptiveCardList extends StatelessWidget {
  const AdaptiveCardList({
    super.key,
    required this.itemCount,
    required this.itemBuilder,
    this.header,
    this.padding = EdgeInsets.zero,
    this.physics,
    this.spacing = 10,
    this.minCardWidth = 380,
  });

  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final Widget? header;
  final EdgeInsets padding;
  final ScrollPhysics? physics;
  final double spacing;
  final double minCardWidth;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = adaptiveColumns(
          constraints.maxWidth - padding.horizontal,
          minCardWidth: minCardWidth,
          spacing: spacing,
        );
        final rows = (itemCount / columns).ceil();
        final offset = header == null ? 0 : 1;
        final side = EdgeInsets.symmetric(horizontal: padding.left);
        return ListView.separated(
          physics: physics,
          padding: EdgeInsets.only(top: padding.top, bottom: padding.bottom),
          itemCount: rows + offset,
          separatorBuilder: (_, __) => SizedBox(height: spacing),
          itemBuilder: (context, i) {
            if (header != null && i == 0) return header!;
            final row = i - offset;
            return Padding(
              padding: side,
              child: columns == 1
                  ? itemBuilder(context, row)
                  : _rowOfCards(
                      row: row,
                      columns: columns,
                      itemCount: itemCount,
                      spacing: spacing,
                      itemBuilder: itemBuilder,
                      context: context,
                    ),
            );
          },
        );
      },
    );
  }
}

/// Versión para `CustomScrollView`: va dentro de un `SliverPadding`.
class SliverAdaptiveCards extends StatelessWidget {
  const SliverAdaptiveCards({
    super.key,
    required this.itemCount,
    required this.itemBuilder,
    this.spacing = 10,
    this.minCardWidth = 380,
  });

  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final double spacing;
  final double minCardWidth;

  @override
  Widget build(BuildContext context) {
    return SliverLayoutBuilder(
      builder: (context, constraints) {
        final columns = adaptiveColumns(
          constraints.crossAxisExtent,
          minCardWidth: minCardWidth,
          spacing: spacing,
        );
        if (columns == 1) {
          return SliverList.separated(
            itemCount: itemCount,
            separatorBuilder: (_, __) => SizedBox(height: spacing),
            itemBuilder: itemBuilder,
          );
        }
        return SliverList.separated(
          itemCount: (itemCount / columns).ceil(),
          separatorBuilder: (_, __) => SizedBox(height: spacing),
          itemBuilder: (context, row) => _rowOfCards(
            row: row,
            columns: columns,
            itemCount: itemCount,
            spacing: spacing,
            itemBuilder: itemBuilder,
            context: context,
          ),
        );
      },
    );
  }
}
