import 'package:flutter/material.dart';

/// Limita el ancho del contenido y lo centra. En el celular no cambia nada;
/// en pantallas anchas (web, tablet) evita formularios y listas estirados a
/// todo el ancho, donde los datos quedan muy separados y cuesta leerlos.
class CenteredContent extends StatelessWidget {
  const CenteredContent({
    super.key,
    required this.child,
    this.maxWidth = 760,
  });

  final Widget child;

  /// 760 para formularios y detalles; unos 960 para listas.
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: child,
      ),
    );
  }
}
