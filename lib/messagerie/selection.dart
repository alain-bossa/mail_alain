// ignore_for_file: invalid_use_of_protected_member, unused_element, unused_element_parameter
part of '../main.dart';

extension _Selection on _HomeState {
  List<MimeMessage> get _targets {
    if (_marked.length > 1) return _view.where(_marked.contains).toList();
    return sel == null ? <MimeMessage>[] : [sel!];
  }

  void _click(MimeMessage m) {
    final kb = HardwareKeyboard.instance;
    final ctrl = kb.isControlPressed || kb.isMetaPressed,
        shift = kb.isShiftPressed;
    final from = _anchor ?? sel;
    if (shift && from != null) {
      final a = _view.indexOf(from), b = _view.indexOf(m);
      if (a >= 0 && b >= 0) {
        final lo = a < b ? a : b, hi = a < b ? b : a;
        setState(() {
          _marked
            ..clear()
            ..addAll(_view.sublist(lo, hi + 1));
        });
        _read(m);
        return;
      }
    }
    if (ctrl) {
      setState(() {
        _marked.clear();
        _anchor = m;
        if (_narrow) reading = true;
      });
      _read(m);
      if (_marked.contains(m)) _read(m);
      return;
    }
    setState(() {
      _marked.clear();
      _anchor = m;
    });
    _read(m);
  }

  Widget _drag(MimeMessage m, Widget child) =>
      (Platform.isAndroid || Platform.isIOS) ? child : Draggable<List<MimeMessage>>(
    data: _marked.length > 1 && _marked.contains(m) ? _targets : [m],
    dragAnchorStrategy: pointerDragAnchorStrategy,
    feedback: Material(
      elevation: 6,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        constraints: const BoxConstraints(maxWidth: 320),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.mail_outline, size: 16),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                _marked.length > 1 && _marked.contains(m)
                    ? '${_marked.length} messages'
                    : (_subj(m) ?? '(sans objet)'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    ),
    child: child,
  );

  Future<void> _dropLocal(
    MimeMessage m,
    Directory d, {
    bool quiet = false,
    bool reselect = true,
  }) => _run(() async {
    if (local != null) {
      final f = _lf[m];
      if (f == null || local!.path == d.path) return;
      final base = f.uri.pathSegments.last;
      var t = File('${d.path}${Platform.pathSeparator}$base');
      for (var i = 1; await t.exists(); i++) {
        t = File(
          '${d.path}${Platform.pathSeparator}${base.replaceAll(RegExp(r'\.eml$'), '')} ($i).eml',
        );
      }
      try {
        await f.rename(t.path);
      } catch (_) {
        await f.copy(t.path);
        await f.delete();
      }
    } else {
      await _writeEml(await _fetchFull(m), d);
      await _removeFromServer(m);
    }
    _gone(m, reselect: reselect);
    if (!quiet) _toast('Message classé dans « ${_base(d.path)} »');
  });

  Future<void> _dropServer(
    MimeMessage m,
    Acc ta,
    Mailbox tb, {
    bool quiet = false,
    bool reselect = true,
  }) => _run(() async {
    if (local != null) {
      final f = _lf[m];
      if (f == null) return;
      await imap(ta, (c) async {
        await c.appendMessage(m, targetMailbox: tb, flags: ['\\Seen']);
      });
      await f.delete();
      _gone(m, reselect: reselect);
      if (!quiet) _toast('Message déplacé dans « ${tb.name} »');
      return;
    }
    final sa = _accOf(m), sb = _boxOf(m);
    if (sa == ta && sb.path == tb.path) return;
    if (sa == ta) {
      await imap(sa, (c) async {
        await c.selectMailbox(sb);
        await _uidMoveSafe(c, MessageSequence.fromId(m.uid!, isUid: true), tb);
      });
    } else {
      final src = await _fetchFull(m);
      await imap(ta, (c) async {
        await c.appendMessage(
          src,
          targetMailbox: tb,
          flags: m.isSeen ? ['\\Seen'] : <String>[],
        );
      });
      await imap(sa, (c) async {
        await c.selectMailbox(sb);
        final q = MessageSequence.fromId(m.uid!, isUid: true);
        await c.uidMarkDeleted(q);
        await _expungeUid(c, q);
      });
    }
    _gone(m, reselect: reselect);
    if (!quiet) _toast('Message déplacé dans « ${tb.name} »');
  });

  /// Message à sélectionner après le retrait de [gone] : le premier qui
  /// suit dans la liste affichée, sinon le dernier qui précède.
  MimeMessage? _neighbor(List<MimeMessage> gone) {
    final view = _view;
    final idx = gone.map(view.indexOf).where((i) => i >= 0).toList()..sort();
    if (idx.isEmpty) return null;
    for (var i = idx.last + 1; i < view.length; i++) {
      if (!gone.contains(view[i])) return view[i];
    }
    for (var i = idx.first - 1; i >= 0; i--) {
      if (!gone.contains(view[i])) return view[i];
    }
    return null;
  }

  void _gone(MimeMessage m, {bool reselect = true}) {
    final next = (sel == m && reselect) ? _neighbor([m]) : null;
    setState(() {
      _marked.remove(m);
      msgs.remove(m);
      if (sel == m) {
        sel = null;
        full = null;
        _marked.clear();
        _anchor = next;
      }
    });
    if (next != null && mounted) unawaited(_read(next));
  }

  Future<void> _dropLocalMany(List<MimeMessage> ms, Directory d) async {
    if (ms.length == 1) {
      await _dropLocal(ms.first, d);
      return;
    }
    final hadSel = sel != null && ms.contains(sel);
    final next = hadSel ? _neighbor(ms) : null;
    for (final m in ms) {
      await _dropLocal(m, d, quiet: true, reselect: false);
    }
    _toast('${ms.length} messages classés dans « ${_base(d.path)} »');
    if (hadSel && sel == null && next != null && mounted) {
      unawaited(_read(next));
    }
  }

  Future<void> _dropServerMany(List<MimeMessage> ms, Acc ta, Mailbox tb) async {
    if (ms.length == 1) {
      await _dropServer(ms.first, ta, tb);
      return;
    }
    final hadSel = sel != null && ms.contains(sel);
    final next = hadSel ? _neighbor(ms) : null;
    for (final m in ms) {
      await _dropServer(m, ta, tb, quiet: true, reselect: false);
    }
    _toast('${ms.length} messages déplacés dans « ${tb.name} »');
    if (hadSel && sel == null && next != null && mounted) {
      unawaited(_read(next));
    }
  }

  bool _isSel(MimeMessage m) => m == sel || _marked.contains(m);
}
