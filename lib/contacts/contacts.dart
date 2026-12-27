import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart' show FilePicker;
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../bibliotheques/google_auth.dart';


part 'contacts_google.dart';
part 'contacts_listes.dart';
part 'contacts_modele.dart';

void _noLists(List<ContactList> _) {}

class ContactsPage extends StatefulWidget {
  final List<Contact> contacts;
  final void Function(List<Contact>) onChanged;
  final void Function(String to) onWrite;
  final bool active; // onglet affiché (sert à gérer le bouton « retour » d'Android)
  final List<ContactList> lists;
  final void Function(List<ContactList>) onListsChanged;
  const ContactsPage({super.key, required this.contacts, required this.onChanged, required this.onWrite, this.active = true, this.lists = const [], this.onListsChanged = _noLists});
  @override
  State<ContactsPage> createState() => _ContactsState();
}

class _ContactsState extends State<ContactsPage> {
  Contact? sel;

  bool listsMode = false;

  ContactList? selList;

  bool isNewList = false;

  String lq = '';

  List<String> editMembers = [];

  final listName = TextEditingController();

  bool isNew = false;

  String q = '';

  bool busy = false;

  final name = TextEditingController(), email = TextEditingController(), phone = TextEditingController(), org = TextEditingController(), notes = TextEditingController();

  void _pick(Contact? c, {bool fresh = false}) => setState(() {
    sel = c; isNew = fresh;
    name.text = c?.name ?? ''; email.text = c?.email ?? ''; phone.text = c?.phone ?? ''; org.text = c?.org ?? ''; notes.text = c?.notes ?? '';
  });

  void _save() {
    if (sel == null || (email.text.trim().isEmpty && name.text.trim().isEmpty)) return;
    final c = sel!;
    c.name = name.text.trim(); c.email = email.text.trim(); c.phone = phone.text.trim(); c.org = org.text.trim(); c.notes = notes.text.trim();
    widget.onChanged(isNew ? [...widget.contacts, c] : [...widget.contacts]);
    setState(() => isNew = false);
    _gPush(c);
  }

  void _del() {
    final gone = sel!;
    widget.onChanged(widget.contacts.where((x) => x != gone).toList());
    _pick(null);
    _gDelete(gone);
  }

  // Import de fichiers vCard (.vcf)
  Future<void> _import() async {
    final r = await FilePicker.pickFiles();
    if (r == null) return;
    final out = [...widget.contacts];
    final known = {for (final c in out) c.email.toLowerCase()};
    var n = 0;
    for (final f in r.files) {
      if (f.path == null) continue;
      final txt = utf8
          .decode(await File(f.path!).readAsBytes(), allowMalformed: true)
          .replaceAll(RegExp(r'\r?\n[ \t]'), '');
      for (final card in txt.split('BEGIN:VCARD').skip(1)) {
        String? v(String k) => RegExp(
          '^$k' r'[^:\r\n]*:(.*)$',
          multiLine: true,
          caseSensitive: false,
        ).firstMatch(card)?.group(1)?.trim();
        final e = v('EMAIL') ?? '';
        if (e.isEmpty || !known.add(e.toLowerCase())) continue;
        out.add(
          Contact(
            '${DateTime.now().microsecondsSinceEpoch}$n',
            name: v('FN') ?? '',
            email: e,
            phone: v('TEL') ?? '',
            org: (v('ORG') ?? '').replaceAll(';', ' ').trim(),
          ),
        );
        n++;
      }
    }
    widget.onChanged(out);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$n contact(s) importé(s)')),
      );
    }
  }

  bool listOpen = true;

  double listW = 340;

  bool get _narrow => MediaQuery.sizeOf(context).width < 700;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final narrow = _narrow;
    String key(Contact c) => (c.name.isEmpty ? c.email : c.name).toLowerCase();
    final list = widget.contacts.where((c) => q.isEmpty || key(c).contains(q) || c.email.toLowerCase().contains(q) || c.org.toLowerCase().contains(q)).toList()..sort((a, b) => key(a).compareTo(key(b)));

    final contactsCol = Column(children: [
      Padding(
        padding: const EdgeInsets.all(12),
        child: Column(children: [
          Row(children: [
            Expanded(child: FilledButton.icon(onPressed: () => _pick(Contact(DateTime.now().microsecondsSinceEpoch.toString()), fresh: true), icon: const Icon(Icons.person_add_alt), label: const Text('Nouveau contact'))),
            IconButton(tooltip: 'Importer un fichier .vcf', icon: const Icon(Icons.upload_file), onPressed: _import),
            IconButton(
              tooltip: 'Synchroniser avec Google Contacts',
              icon: busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.sync),
              onPressed: busy ? null : _gsync,
            ),
          ]),
          const SizedBox(height: 8),
          TextField(onChanged: (v) => setState(() => q = v.toLowerCase().trim()), decoration: const InputDecoration(hintText: 'Rechercher un contact', prefixIcon: Icon(Icons.search), isDense: true, border: OutlineInputBorder())),
        ]),
      ),
      Padding(padding: const EdgeInsets.only(bottom: 4), child: Text('${widget.contacts.length} contact(s)', style: TextStyle(fontSize: 12, color: cs.outline))),
      const Divider(height: 1),
      Expanded(child: list.isEmpty
          ? const Center(child: Text('Aucun contact.'))
          : ListView.builder(
          itemCount: list.length,
          itemBuilder: (_, i) {
            final c = list[i];
            return ListTile(
              dense: true,
              selected: c == sel,
              leading: CircleAvatar(radius: 16, child: Text((c.name.isEmpty ? c.email : c.name).isEmpty ? '?' : (c.name.isEmpty ? c.email : c.name)[0].toUpperCase())),
              title: Text(c.name.isEmpty ? c.email : c.name, maxLines: 1, overflow: TextOverflow.ellipsis),
              subtitle: c.name.isEmpty ? null : Text(c.email, maxLines: 1, overflow: TextOverflow.ellipsis),
              onTap: () => _pick(c),
            );
          })),
    ]);

    final listPane = Material(
      color: cs.surface,
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
          child: SegmentedButton<bool>(
            showSelectedIcon: false,
            expandedInsets: EdgeInsets.zero,
            segments: const [
              ButtonSegment(value: false, label: Text('Contacts'), icon: Icon(Icons.person_outline)),
              ButtonSegment(value: true, label: Text('Listes'), icon: Icon(Icons.group_outlined)),
            ],
            selected: {listsMode},
            onSelectionChanged: (s) => setState(() => listsMode = s.first),
          ),
        ),
        Expanded(child: listsMode ? _listsColumn(cs) : contactsCol),
      ]),
    );

    final contactDetail = sel == null
        ? const Center(child: Text('Sélectionnez un contact ou créez-en un.'))
        : Padding(
      padding: const EdgeInsets.all(24),
      child: SingleChildScrollView(child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(isNew ? 'Nouveau contact' : 'Contact', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          TextField(controller: name, decoration: const InputDecoration(labelText: 'Nom')),
          TextField(controller: email, decoration: const InputDecoration(labelText: 'Adresse e-mail')),
          TextField(controller: phone, decoration: const InputDecoration(labelText: 'Téléphone')),
          TextField(controller: org, decoration: const InputDecoration(labelText: 'Organisation')),
          TextField(controller: notes, maxLines: 4, decoration: const InputDecoration(labelText: 'Notes')),
          const SizedBox(height: 16),
          Wrap(spacing: 8, children: [
            FilledButton(onPressed: _save, child: const Text('Enregistrer')),
            OutlinedButton.icon(onPressed: email.text.trim().isEmpty ? null : () => widget.onWrite(sel!.display), icon: const Icon(Icons.edit_outlined), label: const Text('Écrire un message')),
            if (!isNew) TextButton(onPressed: _del, child: Text('Supprimer', style: TextStyle(color: cs.error))),
          ]),
        ]),
      )),
    );

    final detail = listsMode ? _listDetail(cs) : contactDetail;
    final hasDetail = listsMode ? selList != null : sel != null;

    // ── Petit écran : liste OU fiche, avec bouton retour ──
    if (narrow) {
      return PopScope(
        canPop: !(widget.active && hasDetail),
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && widget.active) _back();
        },
        child: !hasDetail
            ? listPane
            : Column(children: [
          Align(
            alignment: Alignment.centerLeft,
            child: IconButton(
              tooltip: 'Retour à la liste',
              icon: const Icon(Icons.arrow_back),
              onPressed: _back,
            ),
          ),
          const Divider(height: 1),
          Expanded(child: detail),
        ]),
      );
    }

    // ── Grand écran : liste à gauche (masquable, largeur réglable) ──
    final maxList = MediaQuery.sizeOf(context).width * .6;
    return Row(children: [
      if (listOpen) ...[
        SizedBox(width: listW.clamp(240.0, maxList), child: listPane),
        MouseRegion(
          cursor: SystemMouseCursors.resizeColumn,
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onHorizontalDragUpdate: (d) => setState(
                  () => listW = (listW + d.delta.dx).clamp(240.0, maxList),
            ),
            child: Container(
              width: 16,
              alignment: Alignment.center,
              child: Container(width: 5, color: cs.outlineVariant),
            ),
          ),
        ),
      ],
      Expanded(
        child: Column(children: [
          Align(
            alignment: Alignment.centerLeft,
            child: IconButton(
              tooltip: listOpen ? 'Masquer la liste' : 'Afficher la liste',
              icon: Icon(listOpen ? Icons.menu_open : Icons.menu),
              onPressed: () => setState(() => listOpen = !listOpen),
            ),
          ),
          const Divider(height: 1),
          Expanded(child: detail),
        ]),
      ),
    ]);
  }
}
