import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'photo_viewer.dart';

/// Campo de varias fotos (hasta [maxPhotos]): miniaturas con botón de
/// quitar y botones directos "Tomar foto" / "Galería". Mezcla las fotos que
/// ya estaban guardadas ([initialUrls], al editar) con las nuevas, y avisa
/// el estado vía [onChanged]: qué URLs se conservan y qué fotos nuevas hay
/// que subir. El formulario decide cuándo subirlas.
///
/// Comprime en origen igual que `PhotoPickerField` (1280 px, calidad 60) y
/// respeta su restricción web: cada botón llama a `_pick` directo desde su
/// `onPressed`, sin diálogo ni bottom sheet intermedio, porque el
/// navegador solo abre el selector de archivos dentro del gesto del usuario.
class MultiPhotoPickerField extends StatefulWidget {
  const MultiPhotoPickerField({
    super.key,
    required this.label,
    required this.onChanged,
    this.initialUrls = const [],
    this.maxPhotos = 5,
  });

  final String label;
  final List<String> initialUrls;
  final int maxPhotos;
  final void Function(List<String> keptUrls, List<Uint8List> newPhotos)
      onChanged;

  @override
  State<MultiPhotoPickerField> createState() => _MultiPhotoPickerFieldState();
}

class _MultiPhotoPickerFieldState extends State<MultiPhotoPickerField> {
  late final List<String> _urls = [...widget.initialUrls];
  final List<Uint8List> _photos = [];
  bool _busy = false;

  int get _total => _urls.length + _photos.length;
  bool get _full => _total >= widget.maxPhotos;

  void _notify() => widget.onChanged([..._urls], [..._photos]);

  Future<void> _pick(ImageSource source) async {
    if (_full) return;
    setState(() => _busy = true);
    try {
      final file = await ImagePicker().pickImage(
        source: source,
        imageQuality: 60,
        maxWidth: 1280,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      setState(() => _photos.add(bytes));
      _notify();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('No se pudo abrir: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _removeUrl(int i) {
    setState(() => _urls.removeAt(i));
    _notify();
  }

  void _removePhoto(int i) {
    setState(() => _photos.removeAt(i));
    _notify();
  }

  Widget _removable({required Widget child, required VoidCallback onRemove}) {
    return Stack(
      children: [
        child,
        Positioned(
          top: 2,
          right: 2,
          child: Material(
            color: Colors.black54,
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onRemove,
              child: const Padding(
                padding: EdgeInsets.all(4),
                child: Icon(Icons.close, color: Colors.white, size: 16),
              ),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: Text(widget.label, style: theme.textTheme.titleSmall)),
            Text(
              '$_total/${widget.maxPhotos}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.72),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (_total == 0)
          Container(
            height: 96,
            width: double.infinity,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: theme.colorScheme.outline.withValues(alpha: 0.4),
              ),
              color: theme.colorScheme.surfaceContainerHighest,
            ),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.add_a_photo_outlined,
                    color: theme.colorScheme.primary,
                    size: 26,
                  ),
                  const SizedBox(height: 6),
                  Text('Sin fotos todavía', style: theme.textTheme.bodySmall),
                ],
              ),
            ),
          )
        else
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (var i = 0; i < _urls.length; i++)
                _removable(
                  child: PhotoThumb(urls: _urls, index: i),
                  onRemove: () => _removeUrl(i),
                ),
              for (var i = 0; i < _photos.length; i++)
                _removable(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: SizedBox(
                      width: 88,
                      height: 88,
                      child: Image.memory(_photos[i], fit: BoxFit.cover),
                    ),
                  ),
                  onRemove: () => _removePhoto(i),
                ),
              if (_busy)
                const SizedBox(
                  width: 88,
                  height: 88,
                  child: Center(child: CircularProgressIndicator()),
                ),
            ],
          ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed:
                    (_busy || _full) ? null : () => _pick(ImageSource.camera),
                icon: const Icon(Icons.photo_camera_outlined),
                label: const Text('Tomar foto'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                onPressed:
                    (_busy || _full) ? null : () => _pick(ImageSource.gallery),
                icon: const Icon(Icons.photo_library_outlined),
                label: const Text('Galería'),
              ),
            ),
          ],
        ),
        if (_full)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              'Llegaste al máximo de ${widget.maxPhotos} fotos. Quita una '
              'para agregar otra.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.72),
              ),
            ),
          ),
      ],
    );
  }
}
