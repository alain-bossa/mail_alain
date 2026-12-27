import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'drag_out_export.dart';

/// Canal vers le code Windows (windows/runner/drag_channel.cpp) qui lance le vrai glisser-déposer du système.
const _channel = MethodChannel('courrier/drag');

/// Conservé pour compatibilité : ne fait rien de particulier.
Widget dragOut({
  required String name,
  required Uint8List? Function() data,
  required Widget child,
}) =>
    child;

/// Pièce jointe : glisser vers l'Explorateur (Windows), clic droit et icônes en secours.
class AttachmentExportFallback extends StatefulWidget {
  final String name;
  final Uint8List? Function() data;
  final VoidCallback? onOpen;
  final Widget child;

  const AttachmentExportFallback({
    super.key,
    required this.name,
    required this.data,
    required this.child,
    this.onOpen,
  });

  @override
  State<AttachmentExportFallback> createState() => _AttachmentExportFallbackState();
}

class _AttachmentExportFallbackState extends State<AttachmentExportFallback> {
  Offset? _origin;
  bool _started = false;
  static bool _warned = false;

  Future<void> _beginDrag(int pointer) async {
    final f = await DragOutExport.writeTempFile(widget.name, widget.data);
    if (f == null) return;
    // le clic en cours ne doit pas être pris pour un « clic » sur la pièce jointe (qui l'ouvrirait)
    GestureBinding.instance.cancelPointer(pointer);
    try {
      await _channel.invokeMethod('start', f.path);
    } on MissingPluginException {
      if (!_warned && mounted) {
        _warned = true;
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Glisser vers l’Explorateur : le code Windows (drag_channel.cpp) n’est pas encore installé. Utilisez le clic droit ou les icônes.')));
      }
    } catch (_) {}
  }

  Future<void> _showMenu(Offset globalPosition) async {
    final overlay = Overlay.of(context).context.findRenderObject() as RenderBox;
    final action = await showMenu<String>(
      context: context,
      position: RelativeRect.fromRect(globalPosition & const Size(40, 40), Offset.zero & overlay.size),
      items: const [
        PopupMenuItem(value: 'save', child: Text('Enregistrer sous…')),
        PopupMenuItem(value: 'explorer', child: Text('Afficher dans l’Explorateur')),
      ],
    );
    if (action == 'save') {
      final savedPath = await DragOutExport.saveAs(widget.name, widget.data);
      if (mounted && savedPath != null) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Enregistré : $savedPath')));
      }
    } else if (action == 'explorer') {
      await DragOutExport.revealInExplorer(widget.name, widget.data);
    }
  }

  @override
  Widget build(BuildContext context) {
    final inner = Platform.isWindows
        ? Listener(
      onPointerDown: (e) {
        _origin = e.position;
        _started = false;
      },
      onPointerMove: (e) {
        if (_started || _origin == null || e.buttons != kPrimaryMouseButton) return;
        if ((e.position - _origin!).distance > 10) {
          _started = true;
          _beginDrag(e.pointer);
        }
      },
      onPointerUp: (_) => _origin = null,
      onPointerCancel: (_) => _origin = null,
      child: GestureDetector(
        onSecondaryTapDown: (d) => _showMenu(d.globalPosition),
        child: widget.child,
      ),
    )
        : widget.child;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(child: inner),
        if (Platform.isWindows)
          IconButton(
            tooltip: 'Afficher dans l’Explorateur',
            icon: const Icon(Icons.folder_open_outlined, size: 18),
            onPressed: () => DragOutExport.revealInExplorer(widget.name, widget.data),
          ),
      ],
    );
  }
}
