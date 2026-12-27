// ignore_for_file: invalid_use_of_protected_member, unused_element, unused_element_parameter
part of 'agenda.dart';

const _api = 'https://www.googleapis.com/calendar/v3';

const _tz = 'Europe/Paris';

 // fuseau envoyé à Google pour les évènements répétés : à adapter si besoin
const _fr = {'daily': 'DAILY', 'weekly': 'WEEKLY', 'monthly': 'MONTHLY', 'yearly': 'YEARLY'};

extension _AgendaGoogle on _CalState {

  Future<void> _newGoogleCal() async {
    final c = g.client;
    if (c == null) {
      _msg('Connectez-vous d’abord à Google Agenda.');
      return;
    }

    final nameCtrl = TextEditingController();
    final idCtrl = TextEditingController();
    var mode = 'create'; // 'create' | 'add_id'

    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => StatefulBuilder(
        builder: (d, setD) => AlertDialog(
          title: const Text('Nouvel agenda Google'),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'create', label: Text('Créer')),
                    ButtonSegment(value: 'add_id', label: Text('Ajouter par ID')),
                  ],
                  selected: {mode},
                  onSelectionChanged: (s) => setD(() => mode = s.first),
                ),
                const SizedBox(height: 12),
                if (mode == 'create')
                  TextField(
                    controller: nameCtrl,
                    autofocus: true,
                    decoration: const InputDecoration(labelText: 'Nom de l’agenda'),
                  )
                else
                  TextField(
                    controller: idCtrl,
                    autofocus: true,
                    decoration: const InputDecoration(
                      labelText: 'ID de l’agenda (ex. xxx@group.calendar.google.com)',
                    ),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Annuler')),
            FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Valider')),
          ],
        ),
      ),
    );
    if (ok != true) return;

    setState(() { syncing = true; gerr = null; });
    try {
      final headers = {'content-type': 'application/json'};
      if (mode == 'create') {
        final name = nameCtrl.text.trim();
        if (name.isEmpty) return;
        final r = await c.post(
          Uri.parse('$_api/calendars'),
          headers: headers,
          body: jsonEncode({'summary': name, 'timeZone': _tz}),
        );
        _ok(r);
        final gid = jsonDecode(r.body)['id'] as String;
        final cid = 'g:$gid';
        if (!cals.any((x) => x.id == cid)) {
          cals.add(Cal(cid, name, _palette[cals.length % _palette.length], true, gid, false));
        }
      } else {
        final gid = idCtrl.text.trim();
        if (gid.isEmpty) return;
        final r = await c.post(
          Uri.parse('$_api/users/me/calendarList'),
          headers: headers,
          body: jsonEncode({'id': gid}),
        );
        _ok(r);
      }
      await _save();
      await _sync(quiet: true);
      _msg('Agenda Google ajouté.');
    } catch (e) {
      gerr = '$e';
      _msg('Google Agenda : $e');
    } finally {
      if (mounted) setState(() => syncing = false);
    }
  }

  void _ok(http.Response r) {
    if (r.statusCode < 400) return;
    var m = r.body;
    try { m = jsonDecode(r.body)['error']['message']; } catch (_) {}
    throw 'HTTP ${r.statusCode} : $m';
  }

  int _hex(String? h) => h == null || h.length != 7 ? 0xFF1B63D6 : int.parse('FF${h.substring(1)}', radix: 16);
  Uri _evsUrl(String cal) => Uri.parse('$_api/calendars/${Uri.encodeComponent(cal)}/events');
  Uri _evUrl(String cal, String ev) => Uri.parse('$_api/calendars/${Uri.encodeComponent(cal)}/events/${Uri.encodeComponent(ev)}');

  Ev? _fromG(String cid, Map<String, dynamic> e) {
    if (e['status'] == 'cancelled') return null;
    final s = e['start'] as Map<String, dynamic>?, en = e['end'] as Map<String, dynamic>?;
    if (s == null || en == null) return null;
    final all = s['date'] != null;
    DateTime a, b;
    if (all) {
      a = DateTime.parse(s['date']);
      b = _add(DateTime.parse(en['date']), -1); // Google : fin exclusive
      if (b.isBefore(a)) b = a;
    } else {
      a = DateTime.parse(s['dateTime']).toLocal();
      b = DateTime.parse(en['dateTime']).toLocal();
    }
    return Ev(e['id'], e['summary'] ?? '(sans titre)', cid, a, b, allDay: all, place: e['location'] ?? '', notes: e['description'] ?? '')..gid = e['id'];
  }

  Map<String, dynamic> _toG(Ev e) {
    String p(int v) => v.toString().padLeft(2, '0');
    String d(DateTime t) => '${t.year}-${p(t.month)}-${p(t.day)}';
    String loc(DateTime t) => '${d(t)}T${p(t.hour)}:${p(t.minute)}:00';
    String ics(DateTime t) { final x = t.toUtc(); return '${x.year}${p(x.month)}${p(x.day)}T${p(x.hour)}${p(x.minute)}${p(x.second)}Z'; }
    List<String>? rec;
    if (e.freq != 'none') {
      var r = 'RRULE:FREQ=${_fr[e.freq]};INTERVAL=${e.interval < 1 ? 1 : e.interval}';
      if (e.until != null) {
        final u = e.until!;
        r += e.allDay ? ';UNTIL=${u.year}${p(u.month)}${p(u.day)}' : ';UNTIL=${ics(DateTime(u.year, u.month, u.day, 23, 59, 59))}';
      }
      rec = [r];
    }
    return {
      'summary': e.title, 'location': e.place, 'description': e.notes,
      if (e.allDay) ...{'start': {'date': d(e.start)}, 'end': {'date': d(_add(e.end, 1))}}
      else if (rec != null) ...{'start': {'dateTime': loc(e.start), 'timeZone': _tz}, 'end': {'dateTime': loc(e.end), 'timeZone': _tz}}
      else ...{'start': {'dateTime': e.start.toUtc().toIso8601String()}, 'end': {'dateTime': e.end.toUtc().toIso8601String()}},
      if (rec != null) 'recurrence': rec,
    };
  }

  // Google -> ici : calendriers et évènements (60 jours passés, 1 an à venir)
  Future<void> _sync({bool quiet = false}) async {
    final c = g.client;
    if (c == null || syncing) return;
    setState(() { syncing = true; gerr = null; });
    try {
      final r = await c.get(Uri.parse('$_api/users/me/calendarList'));
      _ok(r);
      final keep = <String>{}, failed = <String>{}, fresh = <Ev>[];
      final from = DateTime.now().subtract(const Duration(days: 60)), to = DateTime.now().add(const Duration(days: 365));
      for (final it in (jsonDecode(r.body)['items'] as List)) {
        final gid = it['id'] as String, cid = 'g:$gid';
        if (_hiddenGoogleCals.contains(cid)) continue;
        final name = (it['summaryOverride'] ?? it['summary'] ?? gid) as String;
        final ro = it['accessRole'] == 'reader' || it['accessRole'] == 'freeBusyReader';
        keep.add(cid);
        final k = cals.indexWhere((x) => x.id == cid);
        if (k < 0) { cals.add(Cal(cid, name, _hex(it['backgroundColor']), true, gid, ro)); } else { cals[k].name = name; cals[k].ro = ro; }
        try {
          String? pt;
          do {
            final u = _evsUrl(gid).replace(queryParameters: {
              'singleEvents': 'true', 'orderBy': 'startTime', 'maxResults': '2500',
              'timeMin': from.toUtc().toIso8601String(), 'timeMax': to.toUtc().toIso8601String(),
              if (pt != null) 'pageToken': pt,
            });
            final re = await c.get(u);
            _ok(re);
            final j = jsonDecode(re.body);
            for (final e in (j['items'] as List? ?? [])) {
              final ev = _fromG(cid, e);
              if (ev != null) fresh.add(ev);
            }
            pt = j['nextPageToken'];
          } while (pt != null);
        } catch (_) {
          failed.add(cid);
        }
      }
      cals.removeWhere((x) => x.gid != null && !keep.contains(x.id));
      evs = [...evs.where((e) => !e.cal.startsWith('g:') || failed.contains(e.cal)), ...fresh];
      lastSync = DateTime.now();
      await _save();
    } catch (e) {
      gerr = '$e';
      if (!quiet) _msg('Synchronisation Google : $e');
    }
    if (mounted) setState(() => syncing = false);
  }

  // Ici -> Google : création / modification (changement de calendrier compris)
  Future<void> _gPush(Ev ev, {String? prevCal}) async {
    final c = g.client;
    if (c == null) return;
    try {
      final cal = _cal(ev.cal);
      if (prevCal != null && prevCal != ev.cal) {
        final pc = _cal(prevCal);
        if (pc.gid != null && ev.gid != null) {
          final r = await c.delete(_evUrl(pc.gid!, ev.gid!));
          if (r.statusCode != 404 && r.statusCode != 410) _ok(r);
        }
        ev.gid = null;
      }
      if (cal.gid == null) { ev.gid = null; return; }
      final h = {'content-type': 'application/json'};
      if (ev.gid == null) {
        final r = await c.post(_evsUrl(cal.gid!), headers: h, body: jsonEncode(_toG(ev)));
        _ok(r);
        ev.gid = jsonDecode(r.body)['id'];
      } else {
        _ok(await c.patch(_evUrl(cal.gid!, ev.gid!), headers: h, body: jsonEncode(_toG(ev))));
      }
      await _save();
    } catch (e) {
      _msg('Google : $e');
    }
  }

  Future<void> _gDelete(Ev ev) async {
    final c = g.client, cal = _cal(ev.cal);
    if (c == null || cal.gid == null || ev.gid == null) return;
    try {
      final r = await c.delete(_evUrl(cal.gid!, ev.gid!));
      if (r.statusCode != 404 && r.statusCode != 410) _ok(r);
    } catch (e) {
      _msg('Google : $e');
    }
  }

  Future<bool> _gSetup() async {
    final saved = await g.loadIds();
    final id = TextEditingController(text: saved?.$1 ?? '');
    final sec = TextEditingController(text: saved?.$2 ?? '');
    String? err;
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => StatefulBuilder(
        builder: (d, setD) => AlertDialog(
          title: const Text('Connexion à Google Agenda'),
          content: SizedBox(
            width: 480,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'À faire une seule fois, dans console.cloud.google.com :\n\n'
                        '1. Créez un projet.\n\n'
                        '2. Activez « Google Calendar API » (et « People API » pour les contacts).\n\n'
                        '3. Écran de consentement OAuth : type « Externe », ajoutez votre adresse Gmail comme utilisateur test.\n\n'
                        '4. Identifiants > Créer des identifiants > ID client OAuth > type « Application de bureau ».\n\n'
                        '5. Copiez l’ID client et le code secret ci-dessous (de préférence par copier-coller).',
                    style: TextStyle(fontSize: 13),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: id,
                    autocorrect: false,
                    enableSuggestions: false,
                    decoration: InputDecoration(
                      labelText: 'ID client',
                      hintText: '123456789-xxxx.apps.googleusercontent.com',
                      errorText: err,
                    ),
                  ),
                  TextField(
                    controller: sec,
                    autocorrect: false,
                    enableSuggestions: false,
                    decoration: const InputDecoration(labelText: 'Code secret du client'),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Annuler')),
            FilledButton(
              onPressed: () {
                final i = id.text.trim();
                if (!i.endsWith('.apps.googleusercontent.com') || i.contains(' ')) {
                  setD(() => err = 'L’ID doit se terminer par .apps.googleusercontent.com, sans espace');
                  return;
                }
                Navigator.pop(d, true);
              },
              child: const Text('Continuer'),
            ),
          ],
        ),
      ),
    );
    if (ok != true || id.text.trim().isEmpty || sec.text.trim().isEmpty) return false;
    await g.saveIds(id.text, sec.text);
    return true;
  }

  Future<void> _gConnect() async {
    if (await g.loadIds() == null && !await _gSetup()) return;
    setState(() => syncing = true);
    try {
      await g.signIn();
      gon = true;
    } catch (e) {
      _msg('Connexion Google impossible : $e');
    }
    if (mounted) setState(() => syncing = false);
    if (gon) await _sync();
  }

  Future<void> _gOut() async {
    await g.signOut();
    setState(() {
      gon = false; gerr = null; lastSync = null;
      cals.removeWhere((c) => c.gid != null);
      evs.removeWhere((e) => e.cal.startsWith('g:'));
      if (cals.isEmpty) cals.add(Cal('local', 'Calendrier local', 0xFF1B63D6));
    });
    _save();
  }

  Future<void> _deleteGoogleCal(Cal cal) async {
    final client = g.client;
    final gid = cal.gid;
    if (client == null || gid == null) return;

    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text('Retirer « ${cal.name} »'),
        content: const Text(
          'L’agenda ne sera pas supprimé : il sera simplement retiré de la liste.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Retirer')),
        ],
      ),
    );
    if (ok != true) return;

    setState(() {
      syncing = true;
      gerr = null;
    });

    var removedRemote = false;
    try {
      final encoded = Uri.encodeComponent(gid);
      final resp = await client.delete(Uri.parse('$_api/users/me/calendarList/$encoded'));
      if (resp.statusCode == 404 || resp.statusCode == 410) {
        removedRemote = true;
      } else if (resp.statusCode < 400) {
        removedRemote = true;
      } else if (resp.statusCode == 403) {
        // Propriétaire : Google refuse le retrait de calendarList -> on masque localement
        _hiddenGoogleCals.add(cal.id);
      } else {
        _ok(resp);
      }

      setState(() {
        cals.removeWhere((x) => x.id == cal.id);
        evs.removeWhere((e) => e.cal == cal.id);
      });
      await _save();
      if (removedRemote) {
        await _sync(quiet: true);
      }
      _msg(
        removedRemote
            ? 'Agenda retiré de la liste Google.'
            : 'Agenda masqué de la liste (propriétaire : non supprimé chez Google).',
      );
    } catch (e) {
      gerr = '$e';
      _msg('Google Agenda : $e');
    } finally {
      if (mounted) setState(() => syncing = false);
    }
  }
}
