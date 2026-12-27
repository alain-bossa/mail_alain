import 'dart:io';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';

class DragOutExport {
  /// Écrit les octets dans un dossier temporaire dédié et retourne le fichier créé.
  static Future<File?> writeTempFile(String name, Uint8List? Function() data) async {
    final bytes = data();
    if (bytes == null) return null;

    final safeName = _sanitizeFileName(name);
    final dir = await Directory.systemTemp.createTemp('courrier_');
    final file = File('${dir.path}${Platform.pathSeparator}$safeName');
    await file.writeAsBytes(bytes, flush: true);
    return file;
  }

  /// Ouvre la boîte de dialogue "Enregistrer sous…" (Windows / desktop / mobile).
  static Future<String?> saveAs(String name, Uint8List? Function() data) async {
    final bytes = data();
    if (bytes == null) return null;

    final safeName = _sanitizeFileName(name);
    final outputPath = await FilePicker.saveFile(
      dialogTitle: 'Enregistrer la pièce jointe',
      fileName: safeName,
      bytes: bytes,
    );
    if (outputPath == null) return null;

    final file = File.fromUri(Uri.parse(outputPath));
    if (!await file.exists()) {
      await file.writeAsBytes(bytes, flush: true);
    }
    return file.path;
  }

  /// Ouvre l'Explorateur Windows en sélectionnant le fichier temporaire.
  static Future<void> revealInExplorer(String name, Uint8List? Function() data) async {
    final file = await writeTempFile(name, data);
    if (file == null) return;

    if (Platform.isWindows) {
      await Process.run('explorer.exe', ['/select,', file.path]);
    } else if (Platform.isMacOS) {
      await Process.run('open', ['-R', file.path]);
    }
  }

  static String _sanitizeFileName(String name) {
    final cleaned = name.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_').trim();
    return cleaned.isEmpty ? 'piece_jointe' : cleaned;
  }
}
