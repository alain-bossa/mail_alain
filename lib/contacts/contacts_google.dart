// ignore_for_file: invalid_use_of_protected_member, unused_element, unused_element_parameter
part of 'contacts.dart';

// ───── Synchronisation avec Google Contacts (People API) ─────
const _fields = 'names,emailAddresses,phoneNumbers,organizations,biographies';

extension _ContactsGoogle on _ContactsState {
  void _msg(String m) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  void _ok(http.Response r) {
    if (r.statusCode < 400) return;
    var m = r.body;
    try { m = jsonDecode(r.body)['error']['message']; } catch (_) {}
    final hint = r.statusCode == 403 ? '\nActivez « People API » dans Google Cloud, puis reconnectez-vous (page Calendrier : Déconnecter, puis Se connecter) pour accepter la permission « Contacts ».' : '';
    throw 'HTTP ${r.statusCode} : $m$hint';
  }

  // probe = true : vérifie que la permission « Contacts » est bien accordée ; sinon, relance la connexion Google
  Future<http.Client> _client({bool probe = false}) async {
    final g = GoogleAuth.shared;
    if (g.client == null && !await g.restore()) {
      if (await g.loadIds() == null) throw 'Connectez-vous d’abord à Google dans la page Calendrier.';
      await g.signIn();
    }
    if (probe) {
      Future<void> test() async => _ok(await g.client!.get(Uri.https('people.googleapis.com', '/v1/people/me/connections', {'personFields': 'names', 'pageSize': '1'})));
      try {
        await test();
      } catch (e) {
        if (!e.toString().contains('insufficient_scope')) rethrow;
        _msg('La permission « Contacts » manque : la page de connexion Google va s’ouvrir. Cochez bien toutes les autorisations.');
        await g.signOut();
        await g.signIn();
        try {
          await test();
        } catch (e2) {
          if (!e2.toString().contains('insufficient_scope')) rethrow;
          throw 'La permission « Contacts » n’a pas été accordée. Recommencez en cochant toutes les cases. Si Google ne la propose pas, retirez l’application sur myaccount.google.com/permissions, puis reconnectez-vous.';
        }
      }
    }
    return g.client!;
  }

  Map<String, dynamic> _toG(Contact c) {
    final p = c.name.trim().split(RegExp(r'\s+'));
    return {
      if (c.name.trim().isNotEmpty) 'names': [{'givenName': p.first, if (p.length > 1) 'familyName': p.skip(1).join(' ')}],
      if (c.email.isNotEmpty) 'emailAddresses': [{'value': c.email}],
      if (c.phone.isNotEmpty) 'phoneNumbers': [{'value': c.phone}],
      if (c.org.isNotEmpty) 'organizations': [{'name': c.org}],
      if (c.notes.isNotEmpty) 'biographies': [{'value': c.notes, 'contentType': 'TEXT_PLAIN'}],
    };
  }

  Contact? _fromG(Map<String, dynamic> p) {
    String f(String k, String sub) {
      final l = p[k] as List?;
      return l == null || l.isEmpty ? '' : (l.first[sub] ?? '').toString();
    }
    final c = Contact(p['resourceName'], name: f('names', 'displayName'), email: f('emailAddresses', 'value'), phone: f('phoneNumbers', 'value'), org: f('organizations', 'name'), notes: f('biographies', 'value'), gid: p['resourceName'], etag: p['etag']);
    return c.name.isEmpty && c.email.isEmpty ? null : c;
  }

  // Envoi d'un contact créé ou modifié ici
  Future<void> _gPush(Contact c) async {
    if (GoogleAuth.shared.client == null) return;
    try {
      final cl = await _client();
      final h = {'content-type': 'application/json'};
      if (c.gid == null) {
        final r = await cl.post(Uri.parse('https://people.googleapis.com/v1/people:createContact'), headers: h, body: jsonEncode(_toG(c)));
        _ok(r);
        final j = jsonDecode(r.body);
        c.gid = j['resourceName']; c.etag = j['etag'];
      } else {
        final r = await cl.patch(Uri.parse('https://people.googleapis.com/v1/${c.gid}:updateContact?updatePersonFields=$_fields'), headers: h, body: jsonEncode({..._toG(c), 'etag': c.etag}));
        _ok(r);
        c.etag = jsonDecode(r.body)['etag'];
      }
      widget.onChanged([...widget.contacts]);
    } catch (e) {
      _msg('Google Contacts : $e');
    }
  }

  Future<void> _gDelete(Contact c) async {
    if (c.gid == null || GoogleAuth.shared.client == null) return;
    try {
      final r = await (await _client()).delete(Uri.parse('https://people.googleapis.com/v1/${c.gid}:deleteContact'));
      if (r.statusCode != 404) _ok(r);
    } catch (e) {
      _msg('Google Contacts : $e');
    }
  }

  // Synchronisation complète : Google -> ici (Google prioritaire), puis ici -> Google pour les contacts locaux
  Future<void> _gsync() async {
    setState(() => busy = true);
    try {
      final cl = await _client(probe: true);
      final remote = <Contact>[];
      String? pt;
      do {
        final r = await cl.get(Uri.https('people.googleapis.com', '/v1/people/me/connections', {'personFields': _fields, 'pageSize': '1000', if (pt != null) 'pageToken': pt}));
        _ok(r);
        final j = jsonDecode(r.body);
        for (final p in (j['connections'] as List? ?? [])) {
          final c = _fromG(p);
          if (c != null) remote.add(c);
        }
        pt = j['nextPageToken'];
      } while (pt != null);
      final local = [...widget.contacts];
      final byGid = {for (final c in local) if (c.gid != null) c.gid!: c};
      final result = <Contact>[];
      for (final p in remote) {
        final ex = byGid[p.gid];
        if (ex != null) {
          ex.name = p.name; ex.email = p.email; ex.phone = p.phone; ex.org = p.org; ex.notes = p.notes; ex.etag = p.etag;
          result.add(ex);
        } else {
          final k = p.email.isEmpty ? -1 : local.indexWhere((c) => c.gid == null && c.email.toLowerCase() == p.email.toLowerCase());
          if (k >= 0) { local[k].gid = p.gid; local[k].etag = p.etag; result.add(local[k]); } else { result.add(p); }
        }
      }
      final toCreate = local.where((c) => c.gid == null && !result.contains(c) && (c.email.isNotEmpty || c.name.isNotEmpty)).toList();
      final removed = local.where((c) => c.gid != null && !remote.any((p) => p.gid == c.gid)).length;
      var sent = 0;
      for (final c in toCreate) {
        final r = await cl.post(Uri.parse('https://people.googleapis.com/v1/people:createContact'), headers: {'content-type': 'application/json'}, body: jsonEncode(_toG(c)));
        _ok(r);
        final j = jsonDecode(r.body);
        c.gid = j['resourceName']; c.etag = j['etag'];
        result.add(c);
        sent++;
      }
      widget.onChanged(result);
      _pick(null);
      _msg('Google Contacts : ${remote.length} reçu(s), $sent envoyé(s)${removed > 0 ? ', $removed supprimé(s) (retirés chez Google)' : ''}.');
    } catch (e) {
      _msg('Google Contacts : $e');
    }
    if (mounted) setState(() => busy = false);
  }
}
