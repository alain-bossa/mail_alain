// ignore_for_file: invalid_use_of_protected_member, unused_element, unused_element_parameter
part of '../main.dart';

final _conns = <String, ImapClient>{};

final _gates = <String, Future<void>>{};

final _lastUse = <String, DateTime>{};

Future<T> imap<T>(
    Acc a,
    Future<T> Function(ImapClient c) f, {
      bool bg = false,
      Duration? timeout,
    }) async {
  final key = '${a.email}|${a.imapHost}|${bg ? 'bg' : 'ui'}';
  final prev = _gates[key];
  final gate = Completer<void>();
  _gates[key] = gate.future;
  try {
    if (prev != null) {
      try {
        await prev.timeout(timeout ?? const Duration(seconds: 15));
      } catch (_) {}
    }
    for (var attempt = 0; ; attempt++) {
      var c = _conns[key];
      if (c != null &&
          DateTime.now().difference(_lastUse[key] ?? DateTime.now()) >
              const Duration(minutes: 2)) {
        try {
          await c.noop().timeout(const Duration(seconds: 5));
        } catch (_) {
          await _drop(key);
          c = null;
        }
      }
      final fresh = c == null || !c.isConnected;
      try {
        if (fresh) {
          c = await _connect(a);
          _conns[key] = c;
        }
        final r = await f(c);
        _lastUse[key] = DateTime.now();
        return r;
      } catch (e) {
        final m = e.toString().toLowerCase();
        final dead =
            c == null ||
                !c.isConnected ||
                m.contains('socket') ||
                m.contains('closed') ||
                m.contains('connection') ||
                m.contains('timeout') ||
                m.contains('broken');
        if (dead) await _drop(key);
        if (fresh || !dead || attempt > 0) rethrow;
      }
    }
  } finally {
    gate.complete();
  }
}

Future<T> imapBg<T>(Acc a, Future<T> Function(ImapClient c) f) =>
    imap(a, f, bg: true);

Future<ImapClient> _connect(Acc a) async {
  final c = ImapClient(isLogEnabled: false);
  await c.connectToServer(a.imapHost, a.imapPort, isSecure: true);
  await c.login(a.user, a.pass);
  return c;
}

Future<void> _drop(String key) async {
  final c = _conns.remove(key);
  _lastUse.remove(key);
  if (c != null) {
    try {
      await c.disconnect();
    } catch (_) {}
  }
}

Future<void> _expungeUid(ImapClient c, MessageSequence q) async {
  try {
    if (c.serverInfo.supportsUidPlus) {
      await c.uidExpunge(q);
    } else {
      await c.expunge();
    }
  } catch (_) {
    await c.expunge();
  }
}

Future<void> _uidMoveSafe(
    ImapClient c,
    MessageSequence q,
    Mailbox target,
    ) async {
  if (c.serverInfo.supportsMove) {
    await c.uidMove(q, targetMailbox: target);
  } else {
    await c.uidCopy(q, targetMailbox: target);
    await c.uidMarkDeleted(q);
    await _expungeUid(c, q);
  }
}
