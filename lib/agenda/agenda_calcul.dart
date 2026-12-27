// ignore_for_file: invalid_use_of_protected_member, unused_element, unused_element_parameter
part of 'agenda.dart';

extension _AgendaCalcul on _CalState {

  File get _f => File('${widget.dir}${Platform.pathSeparator}calendrier.json');

  void _msg(String m) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> _load() async {
    try {
      final j = jsonDecode(await _f.readAsString());
      final c = (j['cals'] as List).map((e) => Cal.fromJson(e)).toList();
      if (c.isNotEmpty) cals = c;
      evs = (j['evs'] as List).map((e) => Ev.fromJson(e)).toList();
    } catch (_) {}
    if (mounted) setState(() {});
  }

  Future<void> _save() async {
    try {
      await _f.parent.create(recursive: true);
      await _f.writeAsString(jsonEncode({'cals': cals.map((c) => c.toJson()).toList(), 'evs': evs.map((e) => e.toJson()).toList()}));
    } catch (_) {}
  }

  Cal _cal(String id) => cals.firstWhere((c) => c.id == id, orElse: () => cals.first);

  // L'évènement e commence-t-il (une de ses occurrences) le jour cd ?
  bool _startsOn(Ev e, DateTime cd) {
    final st = _d(e.start);
    if (cd.isBefore(st)) return false;
    if (e.until != null && cd.isAfter(_d(e.until!))) return false;
    final n = e.interval < 1 ? 1 : e.interval;
    switch (e.freq) {
      case 'daily': return _days(st, cd) % n == 0;
      case 'weekly': return _days(st, cd) % (7 * n) == 0;
      case 'monthly': return cd.day == st.day && ((cd.year - st.year) * 12 + cd.month - st.month) % n == 0;
      case 'yearly': return cd.month == st.month && cd.day == st.day && (cd.year - st.year) % n == 0;
    }
    return false;
  }

  Ev _occ(Ev e, DateTime cd) {
    final st = e.allDay ? cd : DateTime(cd.year, cd.month, cd.day, e.start.hour, e.start.minute);
    final en = e.allDay ? _add(cd, _days(_d(e.start), _d(e.end))) : st.add(e.end.difference(e.start));
    return Ev(e.id, e.title, e.cal, st, en, allDay: e.allDay, place: e.place, notes: e.notes)..gid = e.gid..master = e;
  }

  List<Ev> _on(DateTime d) {
    final ds = _d(d), de = _add(ds, 1);
    final on = {for (final c in cals) if (c.on) c.id};
    final out = <Ev>[];
    for (final e in evs) {
      if (!on.contains(e.cal)) continue;
      if (e.freq == 'none') {
        if (e.allDay ? !_d(e.start).isAfter(ds) && !_d(e.end).isBefore(ds) : e.start.isBefore(de) && e.end.isAfter(ds)) out.add(e);
      } else {
        final span = _days(_d(e.start), _d(e.end));
        for (var k = 0; k <= span; k++) {
          final cd = _add(ds, -k);
          if (_startsOn(e, cd)) { out.add(_occ(e, cd)); break; }
        }
      }
    }
    out.sort((a, b) => a.start.compareTo(b.start));
    return out;
  }

  void _goto(DateTime d) => setState(() { day = _d(d); mini = DateTime(d.year, d.month, 1); });
  void _shift(int n) => setState(() {
    day = view == 'month' ? DateTime(day.year, day.month + n, 1) : _add(day, 7 * n);
    mini = DateTime(day.year, day.month, 1);
  });

  String get _title {
    if (view == 'week') {
      final m = _monday(day), e = _add(m, 6);
      String s(DateTime t) => _mois[t.month - 1].substring(0, 3);
      return m.month == e.month ? '${m.day} – ${e.day} ${_mois[e.month - 1]} ${e.year}' : '${m.day} ${s(m)}. – ${e.day} ${s(e)}. ${e.year}';
    }
    return '${_mois[day.month - 1][0].toUpperCase()}${_mois[day.month - 1].substring(1)} ${day.year}';
  }
}
