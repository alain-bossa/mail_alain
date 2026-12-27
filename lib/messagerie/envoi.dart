// ignore_for_file: invalid_use_of_protected_member, unused_element, unused_element_parameter
part of '../main.dart';

Future<MimeMessage> buildMsg(
    Acc a, {
      required String to,
      String cc = '',
      String bcc = '',
      required String subject,
      required String html,
      required String plain,
      List<Att> atts = const [],
    }) async {
  final b =
  MessageBuilder.prepareMultipartAlternativeMessage(
    plainText: plain,
    htmlText: html,
  )
    ..from = [MailAddress(a.name, a.email)]
    ..to = _addrs(to)
    ..cc = _addrs(cc)
    ..bcc = _addrs(bcc)
    ..subject = subject;
  for (final t in atts) {
    await b.addFile(File(t.path), MediaType.guessFromFileName(t.name));
  }
  return b.buildMimeMessage();
}

Future<void> saveCopy(Acc a, MimeMessage m, {required bool draft}) =>
    imap(a, (c) async {
      final t = (await c.listMailboxes(recursive: true))
          .where((x) => draft ? x.isDrafts : x.isSent);
      if (t.isEmpty) return;
      await c.appendMessage(
        m,
        targetMailbox: t.first,
        flags: draft ? ['\\Draft'] : ['\\Seen'],
      );
    });

Future<void> smtpSend(Acc a, MimeMessage m) async {
  final s = SmtpClient(a.email.split('@').last, isLogEnabled: false);
  try {
    await s.connectToServer(
      a.smtpHost,
      a.smtpPort,
      isSecure: a.smtpPort == 465,
    );
    await s.ehlo();
    if (a.smtpPort != 465) await s.startTls();
    await s.authenticate(a.user, a.pass, AuthMechanism.plain);
    await s.sendMessage(m);
  } finally {
    try {
      await s.quit();
    } catch (_) {}
  }
}

List<MailAddress> _addrs(String s) => s
    .split(RegExp('[,;]'))
    .map((e) => e.trim())
    .where((e) => e.isNotEmpty)
    .map((e) {
  final m = RegExp(r'^(.*?)\s*<([^>]+)>$').firstMatch(e);
  if (m == null) return MailAddress(null, e);
  final n = m.group(1)!.replaceAll('"', '').trim();
  return MailAddress(n.isEmpty ? null : n, m.group(2)!.trim());
})
    .toList();
