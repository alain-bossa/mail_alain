// ignore_for_file: invalid_use_of_protected_member, unused_element, unused_element_parameter
part of 'agenda.dart';

extension _AgendaVues on _CalState {

  // ───── colonne de gauche : bouton, mini-calendrier, calendriers ─────
  Widget _side(ColorScheme cs) => ListView(padding: const EdgeInsets.all(16), children: [
    FilledButton.icon(onPressed: () => _edit(null, DateTime(day.year, day.month, day.day, 9)), icon: const Icon(Icons.event_available), label: const Text('Nouvel évènement')),
    const SizedBox(height: 16),
    _mini(cs),
    const Divider(height: 28),
    Text('MES CALENDRIERS', style: TextStyle(fontSize: 11, letterSpacing: 1, color: cs.outline, fontWeight: FontWeight.w600)),
    for (final c in cals)
      Row(children: [
        Checkbox(value: c.on, activeColor: Color(c.color), onChanged: (v) { setState(() => c.on = v ?? true); _save(); }),
        Expanded(child: Text(c.name, overflow: TextOverflow.ellipsis)),
        if (c.gid != null)
          IconButton(
            iconSize: 16,
            tooltip: 'Supprimer ou masquer cet agenda Google',
            icon: const Icon(Icons.delete_outline),
            onPressed: syncing ? null : () => _deleteGoogleCal(c),
          )
        else if (cals.length > 1)
          IconButton(
            iconSize: 16,
            tooltip: 'Supprimer ce calendrier et ses évènements',
            icon: const Icon(Icons.close),
            onPressed: () {
              setState(() {
                cals.remove(c);
                evs.removeWhere((e) => e.cal == c.id);
              });
              _save();
            },
          ),
      ]),
    TextButton.icon(onPressed: _newCal, icon: const Icon(Icons.add, size: 18), label: const Text('Nouveau calendrier')),
    if (gon)
      TextButton.icon(
        onPressed: syncing ? null : _newGoogleCal,
        icon: const Icon(Icons.cloud_done_outlined, size: 18),
        label: const Text('Nouvel agenda Google'),
      ),
    const SizedBox(height: 8),
    const Divider(height: 28),
    Text('GOOGLE AGENDA', style: TextStyle(fontSize: 11, letterSpacing: 1, color: cs.outline, fontWeight: FontWeight.w600)),
    const SizedBox(height: 6),
    if (!gon) ...[
      OutlinedButton.icon(onPressed: syncing ? null : _gConnect, icon: const Icon(Icons.cloud_sync_outlined), label: const Text('Se connecter à Google')),
      TextButton(onPressed: syncing ? null : () => _gSetup(), child: const Text('Modifier les identifiants Google')),
    ]
    else ...[
      Text(lastSync == null ? 'Connecté' : 'Connecté · synchronisé à ${_hm(lastSync!)}', style: TextStyle(fontSize: 12, color: cs.outline)),
      Row(children: [
        TextButton.icon(
          onPressed: syncing ? null : () => _sync(),
          icon: syncing ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.sync, size: 18),
          label: const Text('Synchroniser'),
        ),
        TextButton(onPressed: _gOut, child: const Text('Déconnecter')),
      ]),
    ],
    if (gerr != null) Text('Erreur : $gerr', style: TextStyle(fontSize: 12, color: cs.error)),
    const SizedBox(height: 8),
    Text('Les calendriers locaux restent sur ce PC (calendrier.json). Ceux de Google sont synchronisés dans les deux sens, toutes les 5 minutes et à chaque modification.', style: TextStyle(fontSize: 12, color: cs.outline)),
  ]);

  Future<void> _newCal() async {
    final t = TextEditingController();
    final n = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Nouveau calendrier'),
        content: TextField(controller: t, autofocus: true, decoration: const InputDecoration(labelText: 'Nom')),
        actions: [TextButton(onPressed: () => Navigator.pop(d), child: const Text('Annuler')), FilledButton(onPressed: () => Navigator.pop(d, t.text.trim()), child: const Text('Créer'))],
      ),
    );
    if (n == null || n.isEmpty) return;
    setState(() => cals.add(Cal(DateTime.now().microsecondsSinceEpoch.toString(), n, _palette[cals.length % _palette.length])));
    _save();
  }

  Widget _mini(ColorScheme cs) {
    final start = DateTime(mini.year, mini.month, 1 - (DateTime(mini.year, mini.month, 1).weekday - 1));
    return Column(children: [
      Row(children: [
        Text('${_mois[mini.month - 1][0].toUpperCase()}${_mois[mini.month - 1].substring(1)} ${mini.year}', style: const TextStyle(fontWeight: FontWeight.w600)),
        const Spacer(),
        IconButton(iconSize: 18, icon: const Icon(Icons.chevron_left), onPressed: () => setState(() => mini = DateTime(mini.year, mini.month - 1, 1))),
        IconButton(iconSize: 18, icon: const Icon(Icons.chevron_right), onPressed: () => setState(() => mini = DateTime(mini.year, mini.month + 1, 1))),
      ]),
      Row(children: [for (final j in _jours) Expanded(child: Center(child: Text(j.substring(0, 1), style: TextStyle(fontSize: 11, color: cs.outline))))]),
      for (var r = 0; r < 6; r++)
        Row(children: [
          for (var c = 0; c < 7; c++)
            Expanded(child: () {
              final d = DateTime(start.year, start.month, start.day + r * 7 + c);
              final today = _same(d, DateTime.now()), sel = _same(d, day);
              return InkWell(
                onTap: () => _goto(d),
                child: Container(
                  height: 30, alignment: Alignment.center,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: today ? cs.primary : sel ? cs.primaryContainer : null),
                  child: Text('${d.day}', style: TextStyle(fontSize: 12, color: today ? cs.onPrimary : d.month == mini.month ? null : cs.outline)),
                ),
              );
            }()),
        ]),
    ]);
  }

  // ───── vue semaine ─────
  Widget _chip(Ev e) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 1, horizontal: 2),
    child: Material(
      color: Color(_cal(e.cal).color), borderRadius: BorderRadius.circular(4),
      child: InkWell(onTap: () => _edit(e, e.start), child: Padding(padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2), child: SizedBox(width: double.infinity, child: Text(e.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 11))))),
    ),
  );

  Widget _week(ColorScheme cs) {
    final m = _monday(day);
    final days = List.generate(7, (i) => _add(m, i));
    return Column(children: [
      Row(children: [
        const SizedBox(width: 56),
        for (final d in days)
          Expanded(child: InkWell(
            onTap: () => _goto(d),
            child: Container(
              color: _same(d, DateTime.now()) ? cs.primaryContainer : null,
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(children: [
                Text(_jours[d.weekday - 1], style: TextStyle(fontSize: 11, color: cs.outline, fontWeight: FontWeight.w600)),
                Text('${d.day}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
              ]),
            ),
          )),
      ]),
      const Divider(height: 1),
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(width: 56, child: Padding(padding: const EdgeInsets.only(top: 6, left: 6), child: Text('JOURNÉE', style: TextStyle(fontSize: 10, color: cs.outline)))),
        for (final d in days) Expanded(child: Column(children: [for (final e in _on(d).where((e) => e.allDay)) _chip(e)])),
      ]),
      const Divider(height: 1),
      Expanded(child: SingleChildScrollView(
        controller: _sc,
        child: SizedBox(
          height: 24 * _hh,
          child: Row(children: [
            SizedBox(width: 56, child: Stack(children: [for (var h = 0; h < 24; h++) Positioned(top: h * _hh, right: 6, child: Text('${h.toString().padLeft(2, '0')}:00', style: TextStyle(fontSize: 11, color: cs.outline)))])),
            for (final d in days) Expanded(child: _col(d, cs)),
          ]),
        ),
      )),
    ]);
  }

  Widget _col(DateTime d, ColorScheme cs) => LayoutBuilder(builder: (ctx, box) {
    final w = box.maxWidth, ds = _d(d), de = _add(ds, 1);
    final list = _on(d).where((e) => !e.allDay).toList();
    final cols = <DateTime>[], idx = <Ev, int>{};
    for (final e in list) {
      var k = cols.indexWhere((end) => !end.isAfter(e.start));
      if (k < 0) { cols.add(e.end); k = cols.length - 1; } else { cols[k] = e.end; }
      idx[e] = k;
    }
    final n = cols.isEmpty ? 1 : cols.length;
    final now = DateTime.now();
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapUp: (t) => _edit(null, DateTime(d.year, d.month, d.day, (t.localPosition.dy / _hh).floor().clamp(0, 23))),
      child: Stack(children: [
        for (var h = 0; h < 24; h++) Positioned(top: h * _hh, left: 0, right: 0, child: Divider(height: 1, color: cs.outlineVariant)),
        Positioned(top: 0, bottom: 0, left: 0, child: VerticalDivider(width: 1, color: cs.outlineVariant)),
        for (final e in list) () {
          final s = e.start.isBefore(ds) ? ds : e.start, en = e.end.isAfter(de) ? de : e.end;
          final top = (s.hour * 60 + s.minute) / 60 * _hh;
          final hgt = (en.difference(s).inMinutes / 60 * _hh).clamp(20.0, 24 * _hh).toDouble();
          return Positioned(
            top: top, height: hgt, left: w * idx[e]! / n + 1, width: w / n - 3,
            child: Material(
              color: Color(_cal(e.cal).color).withOpacity(.92), borderRadius: BorderRadius.circular(4),
              child: InkWell(onTap: () => _edit(e, e.start), child: Padding(padding: const EdgeInsets.all(4), child: Text('${e.title}\n${_hm(e.start)} – ${_hm(e.end)}', overflow: TextOverflow.fade, style: const TextStyle(color: Colors.white, fontSize: 11)))),
            ),
          );
        }(),
        if (_same(d, now)) Positioned(top: (now.hour * 60 + now.minute) / 60 * _hh, left: 0, right: 0, child: Container(height: 2, color: Colors.red)),
      ]),
    );
  });

  // ───── vue mois ─────
  Widget _month(ColorScheme cs) {
    final first = DateTime(day.year, day.month, 1);
    final start = DateTime(first.year, first.month, 1 - (first.weekday - 1));
    return Column(children: [
      Row(children: [for (final j in _jours) Expanded(child: Center(child: Padding(padding: const EdgeInsets.all(6), child: Text(j, style: TextStyle(fontSize: 11, color: cs.outline)))))]),
      const Divider(height: 1),
      Expanded(child: Column(children: [
        for (var r = 0; r < 6; r++)
          Expanded(child: Row(children: [
            for (var c = 0; c < 7; c++)
              Expanded(child: () {
                final d = DateTime(start.year, start.month, start.day + r * 7 + c);
                final es = _on(d), today = _same(d, DateTime.now());
                return Container(
                  decoration: BoxDecoration(border: Border.all(color: cs.outlineVariant, width: .5)),
                  child: InkWell(
                    onTap: () => _edit(null, DateTime(d.year, d.month, d.day, 9)),
                    child: ListView(physics: const NeverScrollableScrollPhysics(), padding: const EdgeInsets.all(2), children: [
                      Align(alignment: Alignment.topLeft, child: InkWell(
                        onTap: () { _goto(d); setState(() => view = 'week'); },
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                          decoration: BoxDecoration(color: today ? cs.primary : null, borderRadius: BorderRadius.circular(10)),
                          child: Text('${d.day}', style: TextStyle(fontSize: 12, color: today ? cs.onPrimary : d.month == day.month ? null : cs.outline)),
                        ),
                      )),
                      for (final e in es.take(3)) _chip(e),
                      if (es.length > 3) Padding(padding: const EdgeInsets.only(left: 6), child: Text('+ ${es.length - 3}', style: TextStyle(fontSize: 11, color: cs.outline))),
                    ]),
                  ),
                );
              }()),
          ])),
      ])),
    ]);
  }

  // ───── vue agenda (60 jours à partir du jour choisi) ─────
  Widget _agenda(ColorScheme cs) {
    final rows = <Widget>[];
    for (var i = 0; i < 60; i++) {
      final d = _add(day, i), es = _on(d);
      if (es.isEmpty) continue;
      rows.add(Padding(padding: const EdgeInsets.fromLTRB(16, 14, 16, 4), child: Text(_dfmt(d), style: TextStyle(fontWeight: FontWeight.w600, color: _same(d, DateTime.now()) ? cs.primary : null))));
      for (final e in es) {
        rows.add(ListTile(
          dense: true,
          leading: Icon(Icons.circle, size: 12, color: Color(_cal(e.cal).color)),
          title: Text(e.title),
          subtitle: e.place.isEmpty ? null : Text(e.place),
          trailing: Text(e.allDay ? 'Toute la journée' : '${_hm(e.start)} – ${_hm(e.end)}'),
          onTap: () => _edit(e, e.start),
        ));
      }
    }
    return rows.isEmpty ? const Center(child: Text('Aucun évènement dans les 60 prochains jours.')) : Material(child: ListView(children: rows));
  }

  // ───── création / modification ─────
  Future<void> _edit(Ev? e, DateTime when) async {
    if (e != null && e.master != null) e = e.master; // un clic sur une occurrence modifie toute la série
    final isNew = e == null;
    final title = TextEditingController(text: e?.title ?? ''), place = TextEditingController(text: e?.place ?? ''), notes = TextEditingController(text: e?.notes ?? '');
    var calId = e?.cal ?? cals.first.id, allDay = e?.allDay ?? false, freq = e?.freq ?? 'none';
    DateTime? until = e?.until;
    var s = e?.start ?? when, en = e?.end ?? when.add(const Duration(hours: 1));
    final r = await showDialog<String>(
      context: context,
      builder: (dc) => StatefulBuilder(builder: (dc, set) {
        Future<void> pick(bool start, bool time) async {
          final cur = start ? s : en;
          DateTime n;
          if (time) {
            final t = await showTimePicker(context: dc, initialTime: TimeOfDay.fromDateTime(cur));
            if (t == null) return;
            n = DateTime(cur.year, cur.month, cur.day, t.hour, t.minute);
          } else {
            final d = await showDatePicker(context: dc, initialDate: cur, firstDate: DateTime(2000), lastDate: DateTime(2100));
            if (d == null) return;
            n = DateTime(d.year, d.month, d.day, cur.hour, cur.minute);
          }
          set(() {
            if (start) { final dur = en.difference(s); s = n; en = n.add(dur); } else { en = n; }
            if (en.isBefore(s)) en = s;
          });
        }
        Widget line(String l, bool start) {
          final v = start ? s : en;
          return Row(children: [
            SizedBox(width: 50, child: Text(l)),
            TextButton(onPressed: () => pick(start, false), child: Text(_dfmt(v))),
            if (!allDay) TextButton(onPressed: () => pick(start, true), child: Text(_hm(v))),
          ]);
        }
        return AlertDialog(
          title: Text(isNew ? 'Nouvel évènement' : 'Modifier l’évènement'),
          content: SizedBox(width: 440, child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: title, autofocus: true, decoration: const InputDecoration(labelText: 'Titre')),
            DropdownButtonFormField<String>(
              value: calId, decoration: const InputDecoration(labelText: 'Calendrier'),
              items: [
                for (final c in cals)
                  DropdownMenuItem(
                    value: c.id,
                    enabled: !c.ro || c.id == calId,
                    child: Text(c.ro ? '${c.name} (lecture seule)' : c.name),
                  ),
              ],
              onChanged: (v) => set(() => calId = v!),
            ),
            SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Toute la journée'), value: allDay, onChanged: (v) => set(() => allDay = v)),
            line('Début', true),
            line('Fin', false),
            DropdownButtonFormField<String>(
              value: freq, decoration: const InputDecoration(labelText: 'Répétition'),
              items: const [
                DropdownMenuItem(value: 'none', child: Text('Aucune')),
                DropdownMenuItem(value: 'daily', child: Text('Tous les jours')),
                DropdownMenuItem(value: 'weekly', child: Text('Toutes les semaines')),
                DropdownMenuItem(value: 'monthly', child: Text('Tous les mois')),
                DropdownMenuItem(value: 'yearly', child: Text('Tous les ans')),
              ],
              onChanged: (v) => set(() => freq = v!),
            ),
            if (freq != 'none')
              Row(children: [
                const SizedBox(width: 60, child: Text('Jusqu’au')),
                TextButton(
                  onPressed: () async {
                    final d = await showDatePicker(context: dc, initialDate: until != null && !until!.isBefore(s) ? until! : s.add(const Duration(days: 30)), firstDate: _d(s), lastDate: DateTime(2100));
                    if (d != null) set(() => until = d);
                  },
                  child: Text(until == null ? 'Sans fin' : _dfmt(until!)),
                ),
                if (until != null) IconButton(iconSize: 16, tooltip: 'Sans fin', icon: const Icon(Icons.close), onPressed: () => set(() => until = null)),
              ]),
            TextField(controller: place, decoration: const InputDecoration(labelText: 'Lieu')),
            TextField(controller: notes, maxLines: 3, decoration: const InputDecoration(labelText: 'Notes')),
          ]))),
          actions: [
            if (!isNew) TextButton(onPressed: () => Navigator.pop(dc, 'del'), child: Text('Supprimer', style: TextStyle(color: Theme.of(context).colorScheme.error))),
            TextButton(onPressed: () => Navigator.pop(dc), child: const Text('Annuler')),
            FilledButton(onPressed: () => Navigator.pop(dc, 'ok'), child: const Text('Enregistrer')),
          ],
        );
      }),
    );
    if (r == 'ok') {
      var a = s, b = en;
      if (allDay) { a = _d(a); b = _d(b); } else if (!b.isAfter(a)) { b = a.add(const Duration(minutes: 30)); }
      final t = title.text.trim().isEmpty ? 'Sans titre' : title.text.trim();
      if (_cal(calId).ro || (e != null && _cal(e.cal).ro)) { _msg('Ce calendrier Google est en lecture seule.'); return; }
      final prev = e?.cal;
      final ev = e ?? Ev(DateTime.now().microsecondsSinceEpoch.toString(), t, calId, a, b);
      setState(() {
        ev.title = t; ev.cal = calId; ev.start = a; ev.end = b; ev.allDay = allDay; ev.place = place.text; ev.notes = notes.text; ev.freq = freq; ev.until = freq == 'none' ? null : until;
        if (e == null) evs.add(ev);
      });
      _save();
      _gPush(ev, prevCal: prev);
    } else if (r == 'del' && e != null) {
      if (_cal(e.cal).ro) { _msg('Ce calendrier Google est en lecture seule.'); return; }
      setState(() => evs.remove(e));
      _save();
      _gDelete(e);
    }
  }
}
