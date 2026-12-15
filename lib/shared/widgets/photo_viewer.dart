import 'package:flutter/material.dart';

/// Abre el visor a pantalla completa de [urls], empezando en
/// [initialIndex]. Con varias fotos se pasa de una a otra deslizando.
void openPhotoViewer(
  BuildContext context,
  List<String> urls, {
  int initialIndex = 0,
}) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => PhotoViewerPage(urls: urls, initialIndex: initialIndex),
    ),
  );
}

/// Visor de fotos de Storage con zoom (`InteractiveViewer`).
class PhotoViewerPage extends StatefulWidget {
  const PhotoViewerPage({
    super.key,
    required this.urls,
    this.initialIndex = 0,
  });

  final List<String> urls;
  final int initialIndex;

  @override
  State<PhotoViewerPage> createState() => _PhotoViewerPageState();
}

class _PhotoViewerPageState extends State<PhotoViewerPage> {
  late final PageController _controller;
  late int _index;

  @override
  void initState() {
    super.initState();
    _index = widget.initialIndex.clamp(0, widget.urls.length - 1);
    _controller = PageController(initialPage: _index);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final many = widget.urls.length > 1;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: many ? Text('${_index + 1} / ${widget.urls.length}') : null,
      ),
      body: PageView.builder(
        controller: _controller,
        itemCount: widget.urls.length,
        onPageChanged: (i) => setState(() => _index = i),
        itemBuilder: (_, i) => Center(
          child: InteractiveViewer(
            child: Image.network(
              widget.urls[i],
              loadingBuilder: (_, child, progress) => progress == null
                  ? child
                  : const Center(child: CircularProgressIndicator()),
              errorBuilder: (_, __, ___) => const Icon(
                Icons.broken_image_outlined,
                color: Colors.white54,
                size: 48,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Miniatura cuadrada de una foto de Storage; al tocarla abre el visor en
/// esa foto.
class PhotoThumb extends StatelessWidget {
  const PhotoThumb({
    super.key,
    required this.urls,
    required this.index,
    this.size = 88,
  });

  final List<String> urls;
  final int index;
  final double size;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      button: true,
      label: 'Foto ${index + 1} de ${urls.length}. Toca para ampliar.',
      excludeSemantics: true,
      onTap: () => openPhotoViewer(context, urls, initialIndex: index),
      child: InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => openPhotoViewer(context, urls, initialIndex: index),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: SizedBox(
          width: size,
          height: size,
          child: Image.network(
            urls[index],
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => Container(
              color: theme.colorScheme.surfaceContainerHighest,
              child: const Icon(Icons.broken_image_outlined),
            ),
          ),
        ),
      ),
      ),
    );
  }
}
