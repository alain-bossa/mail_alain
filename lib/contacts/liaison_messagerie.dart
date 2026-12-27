// ignore_for_file: invalid_use_of_protected_member, unused_element, unused_element_parameter
part of '../main.dart';

extension _LiaisonContacts on _HomeState {

  /// Adresses du message qui ne sont pas encore dans les contacts, sans doublon.
  /// [only] limite la recherche à une ligne : 'De', 'À' ou 'Cc'.
  List<(MailAddress, String)> _unknownAddresses(MimeMessage m, [String? only]) {
    final seen = <String>{};
    final known = {for (final c in contacts) c.email.trim().toLowerCase()};
    final out = <(MailAddress, String)>[];
    void scan(List<MailAddress>? l, String role) {
      if (only != null && only != role) return;
      for (final a in l ?? const <MailAddress>[]) {
        final e = a.email.trim().toLowerCase();
        if (e.isEmpty || known.contains(e) || !seen.add(e)) continue;
        out.add((a, role));
      }
    }

    scan(m.from, 'De');
    scan(m.to, 'À');
    scan(m.cc, 'Cc');
    return out;
  }

  void _addContacts(List<MailAddress> l) {
    final known = {for (final c in contacts) c.email.trim().toLowerCase()};
    final add = <Contact>[];
    var i = 0;
    for (final a in l) {
      final e = a.email.trim();
      if (e.isEmpty || !known.add(e.toLowerCase())) continue;
      add.add(
        Contact(
          '${DateTime.now().microsecondsSinceEpoch}${i++}',
          name: a.personalName ?? '',
          email: e,
        ),
      );
    }
    if (add.isEmpty) return;
    setState(() => contacts = [...contacts, ...add]);
    saveContacts(_rootPath, contacts);
    _toast(
      add.length == 1
          ? '${add.first.email} ajouté aux contacts'
          : '${add.length} contacts ajoutés',
    );
  }

  Future<void> _addContactsFrom(MimeMessage m, [String? only]) async {
    final c = _unknownAddresses(m, only);
    if (c.isEmpty) return;
    if (c.length == 1) {
      _addContacts([c.first.$1]);
      return;
    }
    final chosen = {for (final x in c) x.$1.email.toLowerCase()};
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => StatefulBuilder(
        builder: (d, set) => AlertDialog(
          title: const Text('Ajouter aux contacts'),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final (a, role) in c)
                    CheckboxListTile(
                      dense: true,
                      value: chosen.contains(a.email.toLowerCase()),
                      title: Text(
                        (a.personalName ?? '').trim().isEmpty
                            ? a.email
                            : a.personalName!.trim(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        '$role · ${a.email}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onChanged: (v) => set(() {
                        if (v == true) {
                          chosen.add(a.email.toLowerCase());
                        } else {
                          chosen.remove(a.email.toLowerCase());
                        }
                      }),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(d, false),
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: chosen.isEmpty ? null : () => Navigator.pop(d, true),
              child: Text('Ajouter (${chosen.length})'),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;
    _addContacts([
      for (final (a, _) in c)
        if (chosen.contains(a.email.toLowerCase())) a,
    ]);
  }

  /// Bouton d'une ligne de l'en-tête (De, À ou Cc) : visible s'il reste des adresses
  /// inconnues sur cette ligne.
  Widget _addContactsButton(MimeMessage m, String role) {
    final n = _unknownAddresses(m, role).length;
    if (n == 0) return const SizedBox.shrink();
    final label = n > 1 ? 'Ajouter aux contacts ($n)' : 'Ajouter aux contacts';
    if (_narrow) {
      return IconButton(
        tooltip: label,
        icon: const Icon(Icons.person_add_alt, size: 20),
        onPressed: () => _addContactsFrom(m, role),
      );
    }
    return TextButton.icon(
      onPressed: () => _addContactsFrom(m, role),
      icon: const Icon(Icons.person_add_alt, size: 16),
      label: Text(label),
    );
  }

  bool _isContact(MimeMessage m) {
    final e = (m.from ?? []).isEmpty ? '' : m.from!.first.email.toLowerCase();
    return e.isEmpty || contacts.any((c) => c.email.toLowerCase() == e);
  }
}
