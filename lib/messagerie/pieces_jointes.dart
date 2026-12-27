// ignore_for_file: invalid_use_of_protected_member, unused_element, unused_element_parameter
part of '../main.dart';

const _openable = {
  'pdf',
  'doc',
  'docx',
  'xls',
  'xlsx',
  'ppt',
  'pptx',
  'txt',
  'rtf',
  'csv',
  'odt',
  'ods',
  'odp',
};

extension _PiecesJointes on _HomeState {

  bool _att(MimeMessage m) => _attC[m] ??= (() {
    try {
      return m.findContentInfo().isNotEmpty;
    } catch (_) {
      return false;
    }
  })();

  Widget _attachments() {
    final l = full!.findContentInfo();
    if (l.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Wrap(
        spacing: 8,
        runSpacing: 6,
        children: [
          for (final i in l)
            AttachmentExportFallback(
              name: _safe(i.fileName ?? 'piece-jointe'),
              data: () => full?.getPart(i.fetchId)?.decodeContentBinary(),
              onOpen: () => _openAtt(i),
              child: InputChip(
                avatar: Icon(
                  _ext(i.fileName ?? '') == 'pdf'
                      ? Icons.picture_as_pdf_outlined
                      : Icons.attach_file,
                  size: 16,
                ),
                label: Text(
                  '${i.fileName ?? 'pièce jointe'} (${((i.size ?? 0) / 1024).ceil()} Ko)',
                ),
                tooltip:
                'Cliquer pour ouvrir · clic droit ou icônes pour exporter',
                onPressed: () => _openAtt(i),
                deleteIcon: const Icon(Icons.download_outlined, size: 18),
                deleteButtonTooltipMessage: 'Enregistrer sous…',
                onDeleted: () => _saveAtt(i),
              ),
            ),
        ],
      ),
    );
  }

  bool get _mobile => Platform.isAndroid || Platform.isIOS;

  Future<void> _cleanTmp() async {
    final dirs = <Directory>[Directory.systemTemp];
    if (_mobile) {
      try {
        dirs.add(await getTemporaryDirectory());
      } catch (_) {}
    }
    for (final base in dirs) {
      try {
        for (final e in base.listSync()) {
          if (e is Directory) {
            final n = e.path.split(RegExp(r'[\\/]')).last;
            if (n.startsWith('courrier_') || n.startsWith('clairmail_compose_')) {
              try {
                e.deleteSync(recursive: true);
              } catch (_) {}
            }
          }
        }
      } catch (_) {}
    }
  }

  String _ext(String n) =>
      n.contains('.') ? n.split('.').last.toLowerCase() : '';

  Future<void> _openAtt(ContentInfo i) => _run(() async {
    final name = _safe(i.fileName ?? 'piece-jointe');
    if (!_openable.contains(_ext(name))) {
      await _saveAtt(i);
      return;
    }
    final data = full!.getPart(i.fetchId)?.decodeContentBinary();
    if (data == null) throw 'Pièce jointe vide';
    // Sur mobile, le fichier doit être dans le dossier de cache de l'application
    // pour que l'application qui l'ouvre puisse y accéder.
    final base = _mobile ? await getTemporaryDirectory() : Directory.systemTemp;
    final dir = await base.createTemp('courrier_');
    final f = File('${dir.path}${Platform.pathSeparator}$name');
    await f.writeAsBytes(data);
    if (_mobile) {
      final r = await OpenFilex.open(f.path);
      if (r.type == ResultType.noAppToOpen) {
        throw 'Aucune application installée ne peut ouvrir un fichier .${_ext(name)}. '
            'Installez Word, WPS Office ou Google Docs, ou utilisez « Enregistrer sous… ».';
      } else if (r.type != ResultType.done) {
        throw r.message;
      }
    } else if (Platform.isWindows) {
      await Process.start('explorer.exe', [f.path]);
    } else {
      await Process.start(Platform.isMacOS ? 'open' : 'xdg-open', [f.path]);
    }
  });

  Future<bool> _openUrl(String rawUrl) async {
    final uri = Uri.tryParse(rawUrl.trim());
    if (uri == null) return false;
    final scheme = uri.scheme.toLowerCase();
    if (scheme != 'http' && scheme != 'https' && scheme != 'mailto') {
      _toast('Lien non pris en charge : $rawUrl');
      return false;
    }
    try {
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok) _toast('Impossible d’ouvrir le lien.');
      return ok;
    } catch (e) {
      _toast('Erreur d’ouverture du lien : $e');
      return false;
    }
  }

  String _safe(String n) => n.replaceAll(RegExp(r'[\\/:*?"<>|\r\n]'), '_');

  Future<void> _saveAtt(ContentInfo i) => _run(() async {
    final data = full!.getPart(i.fetchId)?.decodeContentBinary();
    if (data == null) throw 'Pièce jointe vide';
    final path = await FilePicker.saveFile(
      fileName: i.fileName ?? 'piece-jointe',
      bytes: data,
    );
    if (path != null && path.isNotEmpty) {
      try {
        await File(path).writeAsBytes(data);
      } catch (_) {}
    }
  });
}
