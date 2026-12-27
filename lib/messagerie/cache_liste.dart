// ignore_for_file: invalid_use_of_protected_member, unused_element, unused_element_parameter
part of '../main.dart';

/// Cache de la liste des messages et des dossiers (comme l'index de Thunderbird) :
/// au démarrage, l'interface s'affiche immédiatement avec les données de la
/// dernière session, puis le réseau met à jour en arrière-plan.
extension _CacheListe on _HomeState {
  String get _sepc => Platform.pathSeparator;

  File _listFile(Acc a, Mailbox b) => File(
    '$_cacheRoot$_sepc${_segSafe(a.email)}$_sepc${_segSafe(b.path)}${_sepc}index.json',
  );

  File _foldersFile(Acc a) =>
      File('$_cacheRoot$_sepc${_segSafe(a.email)}${_sepc}folders.json');

  // ───── dossiers ─────
  void _saveFolders(Acc a, List<Mailbox> l) {
    unawaited(() async {
      try {
        final f = _foldersFile(a);
        await f.parent.create(recursive: true);
        await f.writeAsString(
          jsonEncode([
            for (final b in l)
              {
                'n': b.encodedName,
                'p': b.encodedPath,
                's': b.pathSeparator,
                'f': [for (final x in b.flags) x.name],
                'u': _unseen['${a.email}|${b.path}'],
              },
          ]),
        );
      } catch (_) {}
    }());
  }

  List<Mailbox>? _loadFolders(Acc a) {
    try {
      final f = _foldersFile(a);
      if (!f.existsSync()) return null;
      final out = <Mailbox>[];
      for (final e in jsonDecode(f.readAsStringSync()) as List) {
        final names = {for (final x in (e['f'] as List)) x.toString()};
        final b = Mailbox(
          encodedName: e['n'] as String,
          encodedPath: e['p'] as String,
          pathSeparator: e['s'] as String,
          flags: MailboxFlag.values.where((x) => names.contains(x.name)).toList(),
        );
        out.add(b);
        if (e['u'] != null) _unseen['${a.email}|${b.path}'] = e['u'] as int;
      }
      return out.isEmpty ? null : out;
    } catch (_) {
      return null;
    }
  }

  // ───── liste des messages d'un dossier ─────
  Map<String, dynamic> _msgToJson(MimeMessage m) => {
    'uid': m.uid,
    'size': m.size,
    'seen': m.isSeen,
    'flag': m.isFlagged,
    'subj': _subj(m),
    'who': _who(m),
    'date': _dt(m)?.toIso8601String(),
    'att': _att(m),
    'mid': m.getHeaderValue('message-id') ?? '',
    'from': [
      for (final x in m.from ?? <MailAddress>[])
        {'n': x.personalName, 'e': x.email},
    ],
    'to': [
      for (final x in m.to ?? <MailAddress>[])
        {'n': x.personalName, 'e': x.email},
    ],
  };

  MimeMessage _stub(Map<String, dynamic> j) {
    String addrs(String k) => [
      for (final e in (j[k] as List? ?? const []))
        MailAddress(e['n'] as String?, e['e'] as String).encode(),
    ].join(', ');
    final raw = StringBuffer('X-Cache: 1\r\n');
    final from = addrs('from'), to = addrs('to');
    final mid = (j['mid'] ?? '').toString();
    if (from.isNotEmpty) raw.write('From: $from\r\n');
    if (to.isNotEmpty) raw.write('To: $to\r\n');
    if (mid.isNotEmpty) raw.write('Message-ID: $mid\r\n');
    raw.write('\r\n');
    final m = MimeMessage.parseFromText(raw.toString());
    m.uid = j['uid'] as int?;
    m.size = j['size'] as int?;
    m.isSeen = j['seen'] == true;
    m.isFlagged = j['flag'] == true;
    final subj = j['subj'] as String?;
    if (subj != null) _subjC[m] = subj;
    _whoC[m] = (j['who'] ?? '').toString();
    final d = j['date'] as String?;
    if (d != null) _dtC[m] = DateTime.parse(d);
    _attC[m] = j['att'] == true;
    return m;
  }

  void _saveList(Acc a, Mailbox b, List<MimeMessage> l) {
    unawaited(() async {
      try {
        final f = _listFile(a, b);
        await f.parent.create(recursive: true);
        await f.writeAsString(
          jsonEncode([for (final m in l.take(60)) _msgToJson(m)]),
        );
      } catch (_) {}
    }());
  }

  List<MimeMessage>? _loadList(Acc a, Mailbox b) {
    try {
      final f = _listFile(a, b);
      if (!f.existsSync()) return null;
      final out = <MimeMessage>[];
      for (final e in jsonDecode(f.readAsStringSync()) as List) {
        try {
          out.add(_stub(Map<String, dynamic>.from(e as Map)));
        } catch (_) {}
      }
      return out;
    } catch (_) {
      return null;
    }
  }

  /// Au démarrage : affiche tout de suite la boîte regroupée enregistrée.
  void _showCachedUnified() {
    final out = <MimeMessage>[];
    for (final a in accs) {
      final fl = folders[a];
      if (fl == null || fl.isEmpty) continue;
      final b = fl.firstWhere((x) => x.isInbox, orElse: () => fl.first);
      final c = _loadList(a, b);
      if (c == null) continue;
      for (final m in c) {
        _oa[m] = a;
        _ob[m] = b;
      }
      out.addAll(c);
    }
    if (out.isEmpty) return;
    out.sort(
          (x, y) => (_dt(y) ?? DateTime(0)).compareTo(_dt(x) ?? DateTime(0)),
    );
    setState(() {
      unified = true;
      msgs = out.take(100).toList();
    });
  }
}
