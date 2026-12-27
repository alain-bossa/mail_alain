// ignore_for_file: invalid_use_of_protected_member, unused_element, unused_element_parameter
part of '../main.dart';

extension _Lecture on _HomeState {
  static final Set<String> _readingKeys = <String>{};

  String get _cacheRoot => '$_rootPath${Platform.pathSeparator}.cache';

  String _segSafe(String s) => s.replaceAll(RegExp(r'[^a-zA-Z0-9._@-]'), '_');

  File _diskCacheFileForKey(String key) {
    final parts = key.split('|');
    final email = _segSafe(parts.isNotEmpty ? parts[0] : 'acc');
    final boxPath = _segSafe(parts.length > 1 ? parts[1] : 'box');
    final uid = _segSafe(parts.length > 2 ? parts[2] : '0');
    return File(
      '$_cacheRoot${Platform.pathSeparator}$email${Platform.pathSeparator}$boxPath${Platform.pathSeparator}$uid.eml',
    );
  }

  Future<MimeMessage?> _readDiskCache(String key) async {
    try {
      final f = _diskCacheFileForKey(key);
      if (!await f.exists()) return null;
      final raw = utf8.decode(await f.readAsBytes(), allowMalformed: true);
      final m = MimeMessage.parseFromText(raw);
      _putCache(key, m);
      return m;
    } catch (_) {
      return null;
    }
  }

  void _writeDiskCache(String key, MimeMessage m) {
    unawaited(() async {
      try {
        final f = _diskCacheFileForKey(key);
        await f.parent.create(recursive: true);
        final tmp = File('${f.path}.tmp');
        await tmp.writeAsString(m.renderMessage(), flush: false);
        try {
          await tmp.rename(f.path);
        } catch (_) {
          await f.writeAsString(m.renderMessage(), flush: false);
          try {
            await tmp.delete();
          } catch (_) {}
        }
      } catch (_) {}
    }());
  }

  String _cacheKey(MimeMessage m) =>
      '${_accOf(m).email}|${_boxOf(m).path}|${m.uid ?? m.hashCode}';

  Future<MimeMessage> _fetchFull(MimeMessage m) => imap(_accOf(m), (c) async {
    await c.selectMailbox(_boxOf(m));
    return (await c.uidFetchMessage(m.uid!, 'BODY.PEEK[]')).messages.first;
  });

  void _markSeenLocal(MimeMessage m) {
    if (m.isSeen) return;
    m.isSeen = true;
    final k = '${_accOf(m).email}|${_boxOf(m).path}';
    _unseen[k] = ((_unseen[k] ?? 1) - 1).clamp(0, 99999);
    if (mounted) setState(() {});
    unawaited(
      imap(_accOf(m), (c) async {
        await c.selectMailbox(_boxOf(m));
        await c.uidMarkSeen(MessageSequence.fromId(m.uid!, isUid: true));
      }).catchError((_) {}),
    );
  }

  Future<void> _open(Acc a, Mailbox b) => _run(() async {
    if (_narrow) setState(() => sideOpen = false);
    unified = false;
    local = null;
    acc = a;
    box = b;
    sel = null;
    full = null;
    _marked.clear();
    setState(() => msgs = _loadList(a, b) ?? <MimeMessage>[]);
    final l = await imap(a, (c) async {
      final m = await c.selectMailbox(b);
      if (m.messagesExists == 0) return <MimeMessage>[];
      final r = await c.fetchRecentMessages(
        messageCount: 50,
        criteria: '(UID FLAGS ENVELOPE BODYSTRUCTURE RFC822.SIZE)',
      );
      return r.messages;
    });
    l.sort((x, y) => (y.uid ?? 0) - (x.uid ?? 0));
    setState(() => msgs = l);
    _saveList(a, b, l);
    _maxUid = _top(l);
    WidgetsBinding.instance.addPostFrameCallback(
          (_) => unawaited(_prefetchAll()),
    );
  });

  Future<void> _openLocal(Directory d) => _run(() async {
    if (_narrow) setState(() => sideOpen = false);
    unified = false;
    acc = null;
    box = null;
    sel = null;
    full = null;
    _marked.clear();
    local = d;
    _lf.clear();
    final l = <MimeMessage>[];
    for (final f in d.listSync().whereType<File>().where(
          (f) => f.path.toLowerCase().endsWith('.eml'),
    )) {
      try {
        final m = MimeMessage.parseFromText(
          utf8.decode(await f.readAsBytes(), allowMalformed: true),
        );
        m.isSeen = true;
        _lf[m] = f;
        l.add(m);
      } catch (_) {}
    }
    l.sort((x, y) => (_dt(y) ?? DateTime(0)).compareTo(_dt(x) ?? DateTime(0)));
    setState(() => msgs = l);
  });

  Future<void> _openUnified() => _run(() async {
    if (_narrow) setState(() => sideOpen = false);
    unified = true;
    local = null;
    acc = null;
    box = null;
    sel = null;
    full = null;
    _marked.clear();
    _oa.clear();
    _ob.clear();
    final l = await _unifiedFetch();
    setState(() => msgs = l);
    WidgetsBinding.instance.addPostFrameCallback(
          (_) => unawaited(_prefetchAll()),
    );
  });

  Future<void> _prefetch(MimeMessage m) async {
    if (_prefetching || local != null) return;
    final i = _view.indexOf(m);
    if (i < 0) return;
    _prefetching = true;
    try {
      for (final j in [i + 1, i + 2, i - 1]) {
        if (!mounted || sel != m || j < 0 || j >= _view.length) continue;
        final n = _view[j];
        if (n.uid == null || (n.size ?? 0) > 1500000) continue;
        final key = _cacheKey(n);
        if (_cache.containsKey(key)) continue;
        if (await _readDiskCache(key) != null) continue;
        final f = await imapBg(_accOf(n), (c) async {
          await c.selectMailbox(_boxOf(n));
          return (await c.uidFetchMessage(
            n.uid!,
            'BODY.PEEK[]',
          )).messages.first;
        });
        _putCache(key, f);
        _writeDiskCache(key, f);
      }
    } catch (_) {
    } finally {
      _prefetching = false;
    }
    if (mounted && sel != null && sel != m) unawaited(_prefetch(sel!));
  }

  /// Garde au plus [maxFiles] messages en cache (les plus récents).
  Future<void> _purgeCache({int maxFiles = 3000}) async {
    try {
      final root = Directory(_cacheRoot);
      if (!await root.exists()) return;
      final files = <File>[];
      await for (final e in root.list(recursive: true)) {
        if (e is File && e.path.endsWith('.eml')) files.add(e);
      }
      if (files.length <= maxFiles) return;
      final when = {for (final f in files) f: (await f.stat()).modified};
      files.sort((a, b) => when[a]!.compareTo(when[b]!));
      for (final f in files.take(files.length - maxFiles)) {
        try {
          await f.delete();
        } catch (_) {}
      }
    } catch (_) {}
  }

  Future<void> _prefetchAll() async {
    if (local != null) return;
    final gen = ++_pfGen;
    final ordered = <MimeMessage>[
      ..._view.where((m) => !m.isSeen),
      ..._view.where((m) => m.isSeen),
    ];
    var n = 0;
    for (final m in ordered) {
      if (!mounted || gen != _pfGen || local != null || n >= 30) return;
      if (m.uid == null || (m.size ?? 0) > 1500000) continue;
      final key = _cacheKey(m);
      if (_cache.containsKey(key)) continue;
      if (await _readDiskCache(key) != null) continue;
      try {
        final f = await imapBg(_accOf(m), (c) async {
          await c.selectMailbox(_boxOf(m));
          return (await c.uidFetchMessage(
            m.uid!,
            'BODY.PEEK[]',
          )).messages.first;
        });
        if (gen == _pfGen) {
          _putCache(key, f);
          _writeDiskCache(key, f);
          n++;
        }
      } catch (_) {
        return;
      }
    }
  }

  void _putCache(String key, MimeMessage f) {
    _cache.remove(key);
    _cache[key] = f;
    while (_cache.length > 200) {
      _cache.remove(_cache.keys.first);
    }
  }

  Future<void> _read(MimeMessage m) async {
    setState(() {
      sel = m;
      if (_narrow) reading = true;
    });
    if (local != null) {
      setState(() => full = m);
      return;
    }
    final key = _cacheKey(m);
    final cached = _cache[key];
    if (cached != null) {
      setState(() => full = cached);
      _markSeenLocal(m);
      unawaited(_prefetch(m));
      return;
    }
    if (m.uid != null) {
      final diskCached = await _readDiskCache(key);
      if (diskCached != null) {
        if (mounted && sel == m) setState(() => full = diskCached);
        _markSeenLocal(m);
        unawaited(_prefetch(m));
        return;
      }
    }
    if (_readingKeys.contains(key)) return;
    _readingKeys.add(key);
    try {
      final f = await imap<MimeMessage?>(
        _accOf(m),
            (c) async {
          if (sel != m) return null;
          await c.selectMailbox(_boxOf(m));
          return (await c.uidFetchMessage(m.uid!, 'BODY.PEEK[]')).messages.first;
        },
        timeout: const Duration(seconds: 4),
      );
      if (f == null) return;
      _putCache(key, f);
      _writeDiskCache(key, f);
      if (mounted && sel == m) setState(() => full = f);
      _markSeenLocal(m);
      unawaited(_prefetch(m));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Erreur : $e')));
      }
    } finally {
      _readingKeys.remove(key);
    }
  }

  Future<void> _relever() async {
    await _sync();
    for (final a in accs) {
      await _folders(a);
    }
    _toast('Courrier relevé');
  }

  Future<void> _run(Future<void> Function() f) async {
    setState(() => busy = true);
    try {
      await f();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Erreur : $e')));
      }
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> _sync() async {
    if (busy) return;
    if (unified) {
      try {
        final old = sel, oa = old == null ? null : _oa[old];
        final l = await _unifiedFetch();
        if (!mounted) return;
        setState(() {
          msgs = l;
          if (old != null) {
            final i = l.indexWhere((m) => m.uid == old.uid && _oa[m] == oa);
            sel = i < 0 ? null : l[i];
            if (sel == null) full = null;
          }
        });
        WidgetsBinding.instance.addPostFrameCallback(
              (_) => unawaited(_prefetchAll()),
        );
      } catch (_) {}
      return;
    }
    if (acc == null || box == null) return;
    try {
      final l = await imapBg(acc!, (c) async {
        final m = await c.selectMailbox(box!);
        if (m.messagesExists == 0) return <MimeMessage>[];
        return (await c.fetchRecentMessages(
          messageCount: 50,
          criteria: '(UID FLAGS ENVELOPE BODYSTRUCTURE RFC822.SIZE)',
        )).messages;
      });
      l.sort((x, y) => (y.uid ?? 0) - (x.uid ?? 0));
      _saveList(acc!, box!, l);
      final fresh = l.where((m) => (m.uid ?? 0) > _maxUid).length;
      if (!mounted) return;
      setState(() {
        msgs = l;
        if (sel != null) {
          final i = l.indexWhere((m) => m.uid == sel!.uid);
          sel = i < 0 ? null : l[i];
          if (sel == null) full = null;
        }
      });
      if (fresh > 0 && _maxUid > 0 && box!.isInbox) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('$fresh nouveau(x) message(s)')));
      }
      _maxUid = _top(l);
      WidgetsBinding.instance.addPostFrameCallback(
            (_) => unawaited(_prefetchAll()),
      );
    } catch (_) {}
  }

  void _toast(String t) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));
    }
  }

  int _top(List<MimeMessage> l) =>
      l.fold(0, (p, m) => (m.uid ?? 0) > p ? (m.uid ?? 0) : p);

  Future<List<MimeMessage>> _unifiedFetch() async {
    final out = <MimeMessage>[];
    await Future.wait(
      accs.map((a) async {
        final fl = folders[a];
        if (fl == null || fl.isEmpty) return;
        final b = fl.firstWhere((x) => x.isInbox, orElse: () => fl.first);
        try {
          final l = await imapBg(a, (c) async {
            final m = await c.selectMailbox(b);
            if (m.messagesExists == 0) return <MimeMessage>[];
            return (await c.fetchRecentMessages(
              messageCount: 30,
              criteria: '(UID FLAGS ENVELOPE BODYSTRUCTURE RFC822.SIZE)',
            )).messages;
          });
          for (final m in l) {
            _oa[m] = a;
            _ob[m] = b;
          }
          out.addAll(l);
          _saveList(a, b, l);
        } catch (_) {
          final c = _loadList(a, b);
          if (c != null) {
            for (final m in c) {
              _oa[m] = a;
              _ob[m] = b;
            }
            out.addAll(c);
          }
        }
      }),
    );
    out.sort(
          (x, y) => (_dt(y) ?? DateTime(0)).compareTo(_dt(x) ?? DateTime(0)),
    );
    return out.take(100).toList();
  }
}