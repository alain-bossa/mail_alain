// ignore_for_file: invalid_use_of_protected_member, unused_element, unused_element_parameter
part of '../main.dart';

LNode _scan(Directory d) {
  final k = d
      .listSync()
      .whereType<Directory>()
      .where((x) => !x.path.split(RegExp(r'[\\/]')).last.startsWith('.'))
      .toList()
    ..sort((a, b) => a.path.toLowerCase().compareTo(b.path.toLowerCase()));
  return LNode(d, k.map(_scan).toList());
}

// ───────────── Dossiers locaux ─────────────
class LNode {
  final Directory dir;
  final List<LNode> kids;
  LNode(this.dir, this.kids);
  String get name => dir.path.split(RegExp(r'[\\/]')).last;
}

extension _DossiersLocaux on _HomeState {
  String _base(String path) => path.split(RegExp(r'[\\/]')).last;

  Iterable<MapEntry<String, Directory>> _flat(LNode n, [String p = '']) sync* {
    for (final k in n.kids) {
      final l = p.isEmpty ? k.name : '$p / ${k.name}';
      yield MapEntry(l, k.dir);
      yield* _flat(k, l);
    }
  }

  Future<void> _importEmlToFolder(Directory targetDir) async {
    try {
      final res = await FilePicker.pickFiles(
        allowMultiple: true,
        type: FileType.custom,
        allowedExtensions: const ['eml'],
      );
      if (res == null) return;

      await targetDir.create(recursive: true);
      var count = 0;

      for (final f in res.files) {
        final srcPath = f.path;
        if (srcPath == null) continue;
        final rawName = f.name.toLowerCase().endsWith('.eml')
            ? f.name
            : '${f.name}.eml';
        final safeName = _safe(rawName);
        var dest = File('${targetDir.path}${Platform.pathSeparator}$safeName');
        if (await dest.exists()) {
          final stamp = DateTime.now().millisecondsSinceEpoch;
          dest = File(
            '${targetDir.path}${Platform.pathSeparator}${stamp}_$safeName',
          );
        }
        await File(srcPath).copy(dest.path);
        count++;
      }

      if (!mounted) return;
      setState(() => lroot = _scan(Directory(_rootPath)));
      if (local != null && local!.path == targetDir.path) {
        await _openLocal(targetDir);
      }
      _toast('$count fichier(s) .eml importé(s)');
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur import .eml : $e')),
        );
      }
    }
  }

  Future<void> _exportFolderEml(Directory sourceDir) async {
    try {
      final emlFiles = sourceDir
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.toLowerCase().endsWith('.eml'))
          .toList();

      if (emlFiles.isEmpty) {
        _toast('Aucun fichier .eml dans ce dossier.');
        return;
      }

      final pickedDir = await FilePicker.getDirectoryPath(
        dialogTitle: 'Choisir le dossier de destination',
      );
      final baseDest = pickedDir != null
          ? Directory(pickedDir)
          : Directory('$_rootPath${Platform.pathSeparator}Exports_eml');

      final folderName = _safe(_base(sourceDir.path));
      final outDir = Directory(
        '${baseDest.path}${Platform.pathSeparator}${folderName}_eml',
      );
      await outDir.create(recursive: true);

      var exported = 0;
      for (final f in emlFiles) {
        final rel = f.path
            .substring(sourceDir.path.length)
            .replaceFirst(RegExp(r'^[\\/]+'), '');
        final target = File('${outDir.path}${Platform.pathSeparator}$rel');
        await target.parent.create(recursive: true);
        await f.copy(target.path);
        exported++;
      }

      _toast('$exported message(s) exporté(s) vers ${outDir.path}');
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur export .eml : $e')),
        );
      }
    }
  }

  Future<void> _localOp(Directory d, String op) async {
    if (op == 'import_eml') {
      await _importEmlToFolder(d);
      return;
    }
    if (op == 'export_eml') {
      await _exportFolderEml(d);
      return;
    }

    try {
      if (op == 'del') {
        final ok = await showDialog<bool>(
          context: context,
          builder: (c) => AlertDialog(
            title: const Text('Supprimer ce dossier local ?'),
            content: Text(
              '« ${_base(d.path)} » et tous les messages classés dedans seront supprimés de ce PC.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c, false),
                child: const Text('Annuler'),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: Theme.of(c).colorScheme.error,
                  foregroundColor: Theme.of(c).colorScheme.onError,
                ),
                onPressed: () => Navigator.pop(c, true),
                child: const Text('Supprimer'),
              ),
            ],
          ),
        );
        if (ok != true) return;
        await d.delete(recursive: true);
      } else {
        final n = (await _ask(
          op == 'new' ? 'Nom du dossier' : 'Nouveau nom',
          op == 'ren' ? _base(d.path) : '',
        ) ??
            '')
            .replaceAll(RegExp(r'[\\/:*?"<>|]'), '_')
            .trim();
        if (n.isEmpty) return;
        if (op == 'new') {
          await Directory(
            '${d.path}${Platform.pathSeparator}$n',
          ).create(recursive: true);
        } else {
          await d.rename('${d.parent.path}${Platform.pathSeparator}$n');
        }
      }
      if (op != 'new' && local != null && local!.path.startsWith(d.path)) {
        setState(() {
          local = null;
          msgs = [];
          sel = null;
          full = null;
          _marked.clear();
        });
      }
      setState(() => lroot = _scan(Directory(_rootPath)));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Erreur : $e')));
      }
    }
  }

  List<Widget> _localTiles(LNode n, int depth) => [
    for (final k in n.kids) ...[
      _row(
        icon: Icons.folder_outlined,
        iconColor: Colors.amber.shade700,
        label: k.name,
        indent: depth,
        selected: local?.path == k.dir.path,
        onTap: () => _openLocal(k.dir),
        menu: const [
          PopupMenuItem(value: 'new', child: Text('Nouveau sous-dossier')),
          PopupMenuItem(value: 'import_eml', child: Text('Importer des .eml…')),
          PopupMenuItem(value: 'export_eml', child: Text('Exporter en .eml…')),
          PopupMenuDivider(),
          PopupMenuItem(value: 'ren', child: Text('Renommer')),
          PopupMenuItem(value: 'del', child: Text('Supprimer')),
        ],
        onMenu: (v) => _localOp(k.dir, v),
        onDrop: (ms) => _dropLocalMany(ms, k.dir),
      ),
      ..._localTiles(k, depth + 1),
    ],
  ];
}