
// ignore_for_file: invalid_use_of_protected_member, unused_element, unused_element_parameter
part of '../main.dart';

/// Étiquette virtuelle des messages dont l'expéditeur est indésirable (jaune foncé).
const kJunkTag = MailTag('junk', 'Indésirable', Color(0xFFB8860B), 0.28);

extension _Indesirables on _HomeState {
  File get _junkFile =>
      File('$_rootPath${Platform.pathSeparator}indesirables.json');

  void _loadJunk() {
    try {
      final f = _junkFile;
      if (!f.existsSync()) return;
      final raw = jsonDecode(f.readAsStringSync());
      if (raw is List) {
        junk
          ..clear()
          ..addAll(raw.map((e) => e.toString().trim().toLowerCase()));
      }
    } catch (_) {}
  }

  void _saveJunk() {
    try {
      _junkFile.parent.createSync(recursive: true);
      _junkFile.writeAsStringSync(jsonEncode(junk.toList()..sort()));
    } catch (_) {}
  }

  /// Vrai si l'adresse de l'expéditeur, ou son domaine (sous-domaines compris),
  /// figure dans la liste des indésirables.
  bool _isJunk(MimeMessage m) {
    if (junk.isEmpty) return false;
    final a = _senderKey(m);
    if (a.isEmpty) return false;
    if (junk.contains(a)) return true;
    final at = a.lastIndexOf('@');
    if (at < 0) return false;
    final parts = a.substring(at + 1).split('.');
    for (var i = 0; i < parts.length - 1; i++) {
      if (junk.contains('@${parts.sublist(i).join('.')}')) return true;
    }
    return false;
  }

  MailTag? get _filterTag => _tagFilter == '_junk'
      ? kJunkTag
      : kDefaultTags.where((t) => t.id == _tagFilter).firstOrNull;

  void _markJunk(MimeMessage m, {bool domain = false}) {
    final a = _senderKey(m);
    if (a.isEmpty || (domain && !a.contains('@'))) return;
    final key = domain ? a.substring(a.lastIndexOf('@')) : a;
    setState(() => junk.add(key));
    _saveJunk();
    _toast(
      '$key ajouté aux indésirables '
          '(${msgs.where(_isJunk).length} message(s) dans cette liste).',
    );
  }

  void _unmarkJunk(MimeMessage m) {
    final a = _senderKey(m);
    final removed = <String>[];
    setState(() {
      if (junk.remove(a)) removed.add(a);
      final at = a.lastIndexOf('@');
      if (at >= 0) {
        final parts = a.substring(at + 1).split('.');
        for (var i = 0; i < parts.length - 1; i++) {
          final d = '@${parts.sublist(i).join('.')}';
          if (junk.remove(d)) removed.add(d);
        }
      }
    });
    _saveJunk();
    if (removed.isNotEmpty) {
      _toast('Retiré des indésirables : ${removed.join(', ')}');
    }
  }

  /// Supprime en une fois les messages indésirables affichés (après confirmation).
  Future<void> _deleteJunk(List<MimeMessage> list) async {
    final ms = [...list];
    if (ms.isEmpty) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Supprimer les indésirables ?'),
        content: Text(
          local != null
              ? '${ms.length} message(s) vont être supprimés de ce dossier local.'
              : '${ms.length} message(s) vont être déplacés dans la corbeille du compte.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(d, true),
            child: Text('Supprimer (${ms.length})'),
          ),
        ],
      ),
    );
    if (ok != true) return;

    final hadSel = sel != null && ms.contains(sel);
    final next = hadSel ? _neighbor(ms) : null;

    await _run(() async {
      if (local != null) {
        for (final m in ms) {
          final f = _lf[m];
          if (f != null && await f.exists()) await f.delete();
        }
      } else {
        // un seul déplacement par compte et par dossier
        final groups = <String, List<MimeMessage>>{};
        for (final m in ms) {
          if (m.uid == null) continue;
          groups
              .putIfAbsent('${_accOf(m).email}|${_boxOf(m).path}', () => [])
              .add(m);
        }
        for (final g in groups.values) {
          final a = _accOf(g.first), b = _boxOf(g.first);
          final trash = (folders[a] ?? <Mailbox>[]).where((x) => x.isTrash);
          await imap(a, (c) async {
            await c.selectMailbox(b);
            final q = MessageSequence.fromIds([
              for (final m in g) m.uid!,
            ], isUid: true);
            if (trash.isNotEmpty && !b.isTrash) {
              await _uidMoveSafe(c, q, trash.first);
            } else {
              await c.uidMarkDeleted(q);
              await _expungeUid(c, q);
            }
          });
        }
      }
      setState(() {
        for (final m in ms) {
          msgs.remove(m);
        }
        _marked.clear();
        if (hadSel) {
          sel = null;
          full = null;
          _anchor = next;
        }
      });
    });
    _toast('${ms.length} message(s) indésirable(s) supprimé(s)');
    if (hadSel && next != null && mounted) unawaited(_read(next));
  }

  Future<void> _manageJunk() {
    final add = TextEditingController();
    return showDialog<void>(
      context: context,
      builder: (d) => StatefulBuilder(
        builder: (d, set) {
          void addEntry() {
            var v = add.text.trim().toLowerCase();
            if (v.isEmpty) return;
            if (!v.contains('@')) v = '@$v';
            junk.add(v);
            _saveJunk();
            add.clear();
            setState(() {});
            set(() {});
          }

          final l = junk.toList()..sort();
          return AlertDialog(
            title: const Text('Expéditeurs indésirables'),
            content: SizedBox(
              width: 440,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Les messages de ces adresses ou domaines sont colorés en '
                          'jaune foncé. Un domaine s’écrit @exemple.com (sous-domaines '
                          'compris). Rien n’est supprimé automatiquement.',
                      style: TextStyle(fontSize: 12),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: add,
                            autocorrect: false,
                            enableSuggestions: false,
                            onSubmitted: (_) => addEntry(),
                            decoration: const InputDecoration(
                              hintText: 'adresse@exemple.com ou @exemple.com',
                              isDense: true,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Ajouter',
                          icon: const Icon(Icons.add),
                          onPressed: addEntry,
                        ),
                      ],
                    ),
                    if (l.isEmpty)
                      const Padding(
                        padding: EdgeInsets.all(12),
                        child: Text('Aucun expéditeur indésirable.'),
                      ),
                    for (final e in l)
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(
                          e.startsWith('@') ? Icons.domain : Icons.alternate_email,
                          size: 18,
                        ),
                        title: Text(e, overflow: TextOverflow.ellipsis),
                        trailing: IconButton(
                          tooltip: 'Retirer',
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () {
                            junk.remove(e);
                            _saveJunk();
                            setState(() {});
                            set(() {});
                          },
                        ),
                      ),
                  ],
                ),
              ),
            ),
            actions: [
              FilledButton(
                onPressed: () => Navigator.pop(d),
                child: const Text('Fermer'),
              ),
            ],
          );
        },
      ),
    );
  }
}
