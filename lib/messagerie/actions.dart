// ignore_for_file: invalid_use_of_protected_member, unused_element, unused_element_parameter
part of '../main.dart';

extension _Actions on _HomeState {

  Future<void> _exportEml([MimeMessage? target]) async {
    final src = target ?? sel;
    if (src == null) return;
    await _run(() async {
      final m = (src == sel && full != null)
          ? full!
          : (local != null
          ? src
          : (_cache[_cacheKey(src)] ?? await _fetchFull(src)));
      final subj = (_subj(m) ?? 'sans objet')
          .replaceAll(RegExp(r'[\\/:*?"<>|\r\n]'), '_')
          .trim();
      final dt = _dt(m) ?? DateTime.now();
      String t(int v) => v.toString().padLeft(2, '0');
      final fileName =
          '${dt.year}${t(dt.month)}${t(dt.day)}-${t(dt.hour)}${t(dt.minute)} '
          '${subj.length > 60 ? subj.substring(0, 60) : subj}.eml';
      final bytes = utf8.encode(m.renderMessage());
      final path = await FilePicker.saveFile(fileName: fileName, bytes: bytes);
      if (path != null && path.isNotEmpty) {
        try {
          await File(path).writeAsBytes(bytes);
        } catch (_) {}
        _toast('Message exporté en .eml');
      }
    });
  }

  Future<void> _delete() async {
    final ms = _targets;
    if (ms.isEmpty) return;
    final next = _neighbor(ms);

    await _run(() async {
      for (final m in ms) {
        if (local != null) {
          final f = _lf[m];
          if (f != null && await f.exists()) await f.delete();
        } else {
          await _removeFromServer(m);
        }
      }
      setState(() {
        for (final m in ms) {
          msgs.remove(m);
        }
        _marked.clear();
        sel = null;
        full = null;
        _anchor = next;
      });
    });

    if (next != null && mounted) unawaited(_read(next));
  }

  Future<void> _fileTo(Directory d) async {
    final ms = _targets;
    if (ms.isEmpty) return;
    var n = 0;
    await _run(() async {
      for (final m in ms) {
        final src = (m == sel && full != null)
            ? full!
            : (local != null
            ? m
            : (_cache[_cacheKey(m)] ?? await _fetchFull(m)));
        await _writeEml(src, d);
        n++;
      }
    });
    if (n == 0 || !mounted) return;
    _toast(
      n == 1
          ? 'Message classé dans « ${_base(d.path)} »'
          : '$n messages classés dans « ${_base(d.path)} »',
    );
    if (fileMove) await _delete();
    if (local?.path == d.path) await _openLocal(d);
  }

  Future<void> _flag(bool star) => _run(() async {
    final ms = _targets;
    if (ms.isEmpty) return;
    final to = star ? !ms.first.isFlagged : !ms.first.isSeen;
    for (final m in ms) {
      if ((star ? m.isFlagged : m.isSeen) == to) continue;
      await imap(_accOf(m), (c) async {
        await c.selectMailbox(_boxOf(m));
        final q = MessageSequence.fromId(m.uid!, isUid: true);
        if (star) {
          if (to) {
            await c.uidMarkFlagged(q);
          } else {
            await c.uidMarkUnflagged(q);
          }
        } else {
          if (to) {
            await c.uidMarkSeen(q);
          } else {
            await c.uidMarkUnseen(q);
          }
        }
      });
      if (star) {
        m.isFlagged = to;
      } else {
        m.isSeen = to;
      }
    }
    setState(() {});
  });

  Future<void> _move(Mailbox t) async {
    final ms = _targets;
    if (ms.isEmpty) return;
    final next = _neighbor(ms);

    await _run(() async {
      if (ms.any((m) => _accOf(m) != _accOf(ms.first))) {
        _toast(
          'Ces messages viennent de comptes différents : glissez-les plutôt vers le dossier voulu.',
        );
        return;
      }
      for (final m in ms) {
        await imap(_accOf(m), (c) async {
          await c.selectMailbox(_boxOf(m));
          await _uidMoveSafe(c, MessageSequence.fromId(m.uid!, isUid: true), t);
        });
      }
      setState(() {
        for (final m in ms) {
          msgs.remove(m);
        }
        _marked.clear();
        sel = null;
        full = null;
        _anchor = next;
      });
    });

    if (sel == null && next != null && mounted) unawaited(_read(next));
  }

  Future<void> _removeFromServer(MimeMessage m) => imap(_accOf(m), (c) async {
    final b = _boxOf(m);
    final trash = (folders[_accOf(m)] ?? <Mailbox>[]).where((x) => x.isTrash);
    await c.selectMailbox(b);
    final q = MessageSequence.fromId(m.uid!, isUid: true);
    if (trash.isNotEmpty && !b.isTrash) {
      await _uidMoveSafe(c, q, trash.first);
    } else {
      await c.uidMarkDeleted(q);
      await _expungeUid(c, q);
    }
  });

  Future<void> _toggleFlag(MimeMessage m) async {
    if (local != null) return;
    await _run(() async {
      await imap(_accOf(m), (c) async {
        await c.selectMailbox(_boxOf(m));
        final q = MessageSequence.fromId(m.uid!, isUid: true);
        if (m.isFlagged) {
          await c.uidMarkUnflagged(q);
        } else {
          await c.uidMarkFlagged(q);
        }
      });
      m.isFlagged = !m.isFlagged;
      setState(() {});
    });
  }

  Future<void> _writeEml(MimeMessage m, Directory d) async {
    final subj = (_subj(m) ?? 'sans objet')
        .replaceAll(RegExp(r'[\\/:*?"<>|\r\n]'), '_')
        .trim();
    final dt = _dt(m) ?? DateTime.now();
    String t(int v) => v.toString().padLeft(2, '0');
    final name =
        '${dt.year}${t(dt.month)}${t(dt.day)}-${t(dt.hour)}${t(dt.minute)} ${subj.length > 60 ? subj.substring(0, 60) : subj}';
    var f = File('${d.path}${Platform.pathSeparator}$name.eml');
    for (var i = 1; await f.exists(); i++) {
      f = File('${d.path}${Platform.pathSeparator}$name ($i).eml');
    }
    await f.writeAsString(m.renderMessage());
  }
}
