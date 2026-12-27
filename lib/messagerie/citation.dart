// ignore_for_file: invalid_use_of_protected_member, unused_element, unused_element_parameter
part of '../main.dart';

String forwardQuoteHtml(MimeMessage m) {
  final cc = (m.cc ?? []).isEmpty ? '' : '<br><b>Cc :</b> ${_esc(_l(m.cc))}';
  return '<div>-------- Message transféré --------</div>'
      '<div><b>Objet :</b> ${_esc(_subj(m) ?? '')}<br><b>Date :</b> ${_dlong(_dt(m))}<br><b>De :</b> ${_esc(_l(m.from))}<br><b>À :</b> ${_esc(_l(m.to))}$cc</div><br>${quotedHtmlOf(m)}';
}

String forwardQuotePlain(MimeMessage m) =>
    '-------- Message transféré --------\nObjet : ${_subj(m) ?? ''}\nDate : ${_dlong(_dt(m))}\nDe : ${_l(m.from)}\nÀ : ${_l(m.to)}\n\n${_plain(m)}';

String quotedHtmlOf(MimeMessage m) {
  final h = m.decodeTextHtmlPart();
  if (h == null || h.trim().isEmpty) {
    return '<div style="white-space:pre-wrap">${_esc(_plain(m))}</div>';
  }
  final styles = RegExp(
    r'<style[\s\S]*?</style>',
    caseSensitive: false,
  ).allMatches(h).map((x) => x.group(0)!).join();
  final body = RegExp(
    r'<body[^>]*>([\s\S]*)</body>',
    caseSensitive: false,
  ).firstMatch(h);
  var inner = body != null ? body.group(1)! : h;
  inner = inner
      .replaceAll(RegExp(r'<script[\s\S]*?</script>', caseSensitive: false), '')
      .replaceAll(
    RegExp(
      r'\son\w+\s*=\s*("[^"]*'
      '"'
      r"|'[^']*')",
      caseSensitive: false,
    ),
    '',
  );
  try {
    for (final i in m.findContentInfo()) {
      final cid = (i.cid ?? '').replaceAll(RegExp(r'^<|>$'), '');
      if (cid.isEmpty || !i.isImage || !inner.contains('cid:$cid')) continue;
      final data = m.getPart(i.fetchId)?.decodeContentBinary();
      if (data == null) continue;
      inner = inner.replaceAll(
        'cid:$cid',
        'data:${i.mediaType?.text ?? 'image/png'};base64,${base64Encode(data)}',
      );
    }
  } catch (_) {}
  return '$styles$inner';
}

String replyQuoteHtml(MimeMessage m) =>
    '<div>Le ${_dlong(_dt(m))}, ${_esc(_who(m))} a écrit :</div><blockquote style="margin:0 0 0 .8ex;border-left:2px solid #ccc;padding-left:1ex">${quotedHtmlOf(m)}</blockquote>';

String replyQuotePlain(MimeMessage m) =>
    'Le ${_dlong(_dt(m))}, ${_who(m)} a écrit :\n${_plain(m).split('\n').map((l) => '> $l').join('\n')}';
