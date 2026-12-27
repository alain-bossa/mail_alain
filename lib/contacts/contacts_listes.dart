// ignore_for_file: invalid_use_of_protected_member, unused_element, unused_element_parameter
part of 'contacts.dart';

// ───── Listes de diffusion ─────
extension _ContactsListes on _ContactsState {
  String _label(Contact c) => c.name.isEmpty ? c.email : c.name;

  Contact? _byId(String id) {
    for (final c in widget.contacts) {
      if (c.id == id) return c;
    }
    return null;
  }

  List<Contact> get _members => [
    for (final id in editMembers)
      if (_byId(id) != null) _byId(id)!,
  ];

  void _pickList(ContactList? l, {bool fresh = false}) => setState(() {
    selList = l;
    isNewList = fresh;
    listName.text = l?.name ?? '';
    editMembers = [...?l?.members];
  });

  void _back() {
    if (listsMode) {
      _pickList(null);
    } else {
      _pick(null);
    }
  }

  void _saveList() {
    final l = selList;
    if (l == null) return;
    final n = listName.text.trim();
    if (n.isEmpty) {
      _msg('Donnez un nom à la liste.');
      return;
    }
    l.name = n;
    l.members = [...editMembers];
    widget.onListsChanged(isNewList ? [...widget.lists, l] : [...widget.lists]);
    setState(() => isNewList = false);
    _msg('Liste « $n » enregistrée.');
  }

  void _delList() {
    final gone = selList;
    if (gone == null) return;
    widget.onListsChanged(widget.lists.where((x) => x != gone).toList());
    _pickList(null);
  }

  void _writeList() {
    final to = _members.where((c) => c.email.isNotEmpty).map((c) => c.display).join(', ');
    if (to.isNotEmpty) widget.onWrite(to);
  }

  Future<void> _addMembers() async {
    final chosen = {...editMembers};
    var f = '';
    final all = [...widget.contacts]
      ..sort((a, b) => _label(a).toLowerCase().compareTo(_label(b).toLowerCase()));
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => StatefulBuilder(
        builder: (d, set) {
          final shown = all
              .where((c) => f.isEmpty || _label(c).toLowerCase().contains(f) || c.email.toLowerCase().contains(f))
              .toList();
          return AlertDialog(
            title: const Text('Membres de la liste'),
            content: SizedBox(
              width: 420,
              height: 420,
              child: Column(children: [
                TextField(
                  onChanged: (v) => set(() => f = v.toLowerCase().trim()),
                  decoration: const InputDecoration(
                    hintText: 'Rechercher un contact',
                    prefixIcon: Icon(Icons.search),
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: shown.isEmpty
                      ? const Center(child: Text('Aucun contact.'))
                      : ListView(children: [
                    for (final c in shown)
                      CheckboxListTile(
                        dense: true,
                        value: chosen.contains(c.id),
                        title: Text(_label(c).isEmpty ? '(sans nom)' : _label(c), maxLines: 1, overflow: TextOverflow.ellipsis),
                        subtitle: c.email.isEmpty
                            ? const Text('Sans adresse e-mail')
                            : (c.name.isEmpty ? null : Text(c.email, maxLines: 1, overflow: TextOverflow.ellipsis)),
                        onChanged: c.email.isEmpty
                            ? null
                            : (v) => set(() {
                          if (v == true) {
                            chosen.add(c.id);
                          } else {
                            chosen.remove(c.id);
                          }
                        }),
                      ),
                  ]),
                ),
              ]),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Annuler')),
              FilledButton(onPressed: () => Navigator.pop(d, true), child: Text('Valider (${chosen.length})')),
            ],
          );
        },
      ),
    );
    if (ok != true) return;
    setState(() {
      editMembers = [
        ...editMembers.where(chosen.contains),
        ...chosen.where((id) => !editMembers.contains(id)),
      ];
    });
  }

  Widget _listsColumn(ColorScheme cs) {
    final l = widget.lists
        .where((x) => lq.isEmpty || x.name.toLowerCase().contains(lq))
        .toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return Column(children: [
      Padding(
        padding: const EdgeInsets.all(12),
        child: Column(children: [
          Row(children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: () => _pickList(ContactList(DateTime.now().microsecondsSinceEpoch.toString(), ''), fresh: true),
                icon: const Icon(Icons.group_add_outlined),
                label: const Text('Nouvelle liste'),
              ),
            ),
            IconButton(
              tooltip: 'Importer une liste (.csv, .txt, .vcf)',
              icon: const Icon(Icons.upload_file),
              onPressed: _importList,
            ),
          ]),
          const SizedBox(height: 8),
          TextField(
            onChanged: (v) => setState(() => lq = v.toLowerCase().trim()),
            decoration: const InputDecoration(
              hintText: 'Rechercher une liste',
              prefixIcon: Icon(Icons.search),
              isDense: true,
              border: OutlineInputBorder(),
            ),
          ),
        ]),
      ),
      Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Text('${widget.lists.length} liste(s)', style: TextStyle(fontSize: 12, color: cs.outline)),
      ),
      const Divider(height: 1),
      Expanded(
        child: l.isEmpty
            ? const Center(child: Text('Aucune liste.'))
            : ListView.builder(
          itemCount: l.length,
          itemBuilder: (_, i) {
            final x = l[i];
            final n = x.members.where((id) => _byId(id) != null).length;
            return ListTile(
              dense: true,
              selected: x == selList,
              leading: const CircleAvatar(radius: 16, child: Icon(Icons.group, size: 18)),
              title: Text(x.name.isEmpty ? '(sans nom)' : x.name, maxLines: 1, overflow: TextOverflow.ellipsis),
              subtitle: Text('$n contact(s)'),
              onTap: () => _pickList(x),
            );
          },
        ),
      ),
    ]);
  }

  Widget _listDetail(ColorScheme cs) {
    if (selList == null) {
      return const Center(child: Text('Sélectionnez une liste ou créez-en une.'));
    }
    final ms = _members;
    return Padding(
      padding: const EdgeInsets.all(24),
      child: SingleChildScrollView(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(isNewList ? 'Nouvelle liste' : 'Liste de contacts', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 12),
            TextField(controller: listName, decoration: const InputDecoration(labelText: 'Nom de la liste')),
            const SizedBox(height: 16),
            Row(children: [
              Text('${ms.length} membre(s)', style: Theme.of(context).textTheme.titleSmall),
              const Spacer(),
              TextButton.icon(
                onPressed: _addMembers,
                icon: const Icon(Icons.person_add_alt),
                label: const Text('Ajouter / retirer'),
              ),
            ]),
            if (ms.isEmpty)
              const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: Text('Aucun membre.')),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final c in ms)
                InputChip(
                  label: Text(_label(c)),
                  tooltip: c.email,
                  onDeleted: () => setState(() => editMembers.remove(c.id)),
                ),
            ]),
            const SizedBox(height: 16),
            Wrap(spacing: 8, children: [
              FilledButton(onPressed: _saveList, child: const Text('Enregistrer')),
              OutlinedButton.icon(
                onPressed: ms.isEmpty ? null : _writeList,
                icon: const Icon(Icons.edit_outlined),
                label: const Text('Écrire à la liste'),
              ),
              OutlinedButton.icon(
                onPressed: ms.isEmpty ? null : _exportList,
                icon: const Icon(Icons.download_outlined),
                label: const Text('Exporter'),
              ),
              if (!isNewList)
                TextButton(onPressed: _delList, child: Text('Supprimer', style: TextStyle(color: cs.error))),
            ]),
          ]),
        ),
      ),
    );
  }

  // ───── Export / import ─────
  String _csvCell(String v) =>
      v.contains(RegExp(r'[;"\r\n]')) ? '"${v.replaceAll('"', '""')}"' : v;

  /// Exporte les membres de la liste affichée en CSV « Nom;Adresse ».
  Future<void> _exportList() async {
    final ms = _members.where((c) => c.email.isNotEmpty).toList();
    if (ms.isEmpty) {
      _msg('Aucun membre avec une adresse à exporter.');
      return;
    }
    final buf = StringBuffer('\uFEFFNom;Adresse\r\n');
    for (final c in ms) {
      buf.write('${_csvCell(c.name)};${_csvCell(c.email)}\r\n');
    }
    final bytes = utf8.encode(buf.toString());
    final base = listName.text.trim().isEmpty ? 'liste' : listName.text.trim();
    final fileName = '${base.replaceAll(RegExp(r'[\\/:*?"<>|\r\n]'), '_')}.csv';
    try {
      final path = await FilePicker.saveFile(fileName: fileName, bytes: bytes);
      if (path != null && path.isNotEmpty) {
        try {
          await File(path).writeAsBytes(bytes);
        } catch (_) {}
        _msg('${ms.length} adresse(s) exportée(s).');
      }
    } catch (e) {
      _msg('Export impossible : $e');
    }
  }

  /// Lit un fichier .csv / .txt (une adresse par ligne, « Nom <adresse> », « Nom;adresse »…)
  /// ou .vcf et renvoie les couples (nom, adresse), sans doublon.
  List<(String, String)> _parseListFile(String txt) {
    final out = <(String, String)>[];
    final seen = <String>{};
    void add(String name, String email) {
      final e = email.trim();
      if (e.isEmpty || !seen.add(e.toLowerCase())) return;
      out.add((name.trim(), e));
    }

    if (txt.toUpperCase().contains('BEGIN:VCARD')) {
      final t = txt.replaceAll(RegExp(r'\r?\n[ \t]'), '');
      for (final card in t.split(RegExp('BEGIN:VCARD', caseSensitive: false)).skip(1)) {
        String? v(String k) => RegExp(
          '^$k' r'[^:\r\n]*:(.*)$',
          multiLine: true,
          caseSensitive: false,
        ).firstMatch(card)?.group(1)?.trim();
        add(v('FN') ?? '', v('EMAIL') ?? '');
      }
      return out;
    }

    final re = RegExp(r"[A-Za-z0-9._%+\-']+@[A-Za-z0-9\-]+(?:\.[A-Za-z0-9\-]+)+");
    for (final line in txt.split(RegExp(r'\r?\n'))) {
      final ms = re.allMatches(line).toList();
      if (ms.isEmpty) continue;
      if (ms.length == 1) {
        final rest = line
            .replaceFirst(ms.first.group(0)!, ' ')
            .replaceAll(RegExp(r'[<>"\t;,]'), ' ')
            .replaceAll(RegExp(r'\s+'), ' ')
            .trim();
        add(rest, ms.first.group(0)!);
      } else {
        for (final m in ms) {
          add('', m.group(0)!);
        }
      }
    }
    return out;
  }

  Future<void> _importList() async {
    final r = await FilePicker.pickFiles();
    if (r == null || r.files.isEmpty || r.files.first.path == null) return;
    final file = r.files.first;
    final bytes = await File(file.path!).readAsBytes();
    String txt;
    try {
      txt = utf8.decode(bytes);
    } catch (_) {
      txt = latin1.decode(bytes); // CSV enregistré en ANSI par Excel
    }
    if (txt.startsWith('\uFEFF')) txt = txt.substring(1);

    final entries = _parseListFile(txt);
    if (entries.isEmpty) {
      _msg('Aucune adresse e-mail trouvée dans ce fichier.');
      return;
    }

    // nom de la liste (par défaut : nom du fichier)
    final defName = file.name.replaceFirst(RegExp(r'\.[^.]*$'), '');
    final nameCtrl = TextEditingController(text: defName);
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Importer une liste'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${entries.length} adresse(s) trouvée(s).'),
            const SizedBox(height: 8),
            TextField(
              controller: nameCtrl,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Nom de la liste',
                helperText: 'Si une liste porte déjà ce nom, les membres y sont ajoutés.',
                helperMaxLines: 2,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Importer')),
        ],
      ),
    );
    final name = nameCtrl.text.trim();
    if (ok != true || name.isEmpty) return;

    // contacts : on retrouve les existants par adresse, on crée les manquants
    final byEmail = {
      for (final c in widget.contacts)
        if (c.email.isNotEmpty) c.email.trim().toLowerCase(): c,
    };
    final created = <Contact>[];
    final ids = <String>[];
    var k = 0;
    for (final (n, e) in entries) {
      var c = byEmail[e.toLowerCase()];
      if (c == null) {
        c = Contact('${DateTime.now().microsecondsSinceEpoch}${k++}', name: n, email: e);
        byEmail[e.toLowerCase()] = c;
        created.add(c);
      }
      if (!ids.contains(c.id)) ids.add(c.id);
    }
    if (created.isNotEmpty) widget.onChanged([...widget.contacts, ...created]);

    // liste : création, ou fusion si le nom existe déjà
    ContactList? target;
    for (final x in widget.lists) {
      if (x.name.trim().toLowerCase() == name.toLowerCase()) target = x;
    }
    if (target == null) {
      target = ContactList(DateTime.now().microsecondsSinceEpoch.toString(), name, ids);
      widget.onListsChanged([...widget.lists, target]);
    } else {
      target.members = [...target.members, ...ids.where((id) => !target!.members.contains(id))];
      widget.onListsChanged([...widget.lists]);
    }
    setState(() => listsMode = true);
    _pickList(target);
    _msg(
      'Liste « $name » : ${ids.length} membre(s)'
          '${created.isEmpty ? '' : ', ${created.length} contact(s) ajouté(s)'}.',
    );
  }
}
