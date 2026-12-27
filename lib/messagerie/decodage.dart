// ignore_for_file: invalid_use_of_protected_member, unused_element, unused_element_parameter
part of '../main.dart';

final _whoC = Expando<String>(),
    _subjC = Expando<String>(),
    _dtC = Expando<DateTime>(),
    _attC = Expando<bool>(),
    _htmlC = Expando<String>(),
    _plainC = Expando<String>();

final _remoteImgSrcRe = RegExp(
  r'''(<img\b[^>]*?)\bsrc\s*=\s*(['"]?)((?:https?:)?\/\/[^'"\s>]+)\2''',
  caseSensitive: false,
);
final _remoteCssUrlRe = RegExp(
  r'''url\(\s*(['"]?)((?:https?:)?\/\/[^'")]+)\1\s*\)''',
  caseSensitive: false,
);

bool _hasRemoteImages(String html) {
  if (html.isEmpty) return false;
  return _remoteImgSrcRe.hasMatch(html) || _remoteCssUrlRe.hasMatch(html);
}

String _sanitizeRemoteImages(String html, {required bool allowRemote}) {
  if (allowRemote || html.isEmpty) return html;
  const blankPx =
      'data:image/gif;base64,R0lGODlhAQABAIAAAAAAAP///yH5BAEAAAAALAAAAAABAAEAAAIBRAA7';
  var out = html.replaceAllMapped(_remoteImgSrcRe, (m) {
    final prefix = m[1]!;
    final url = m[3]!;
    return '$prefix data-blocked-src="$url" src="$blankPx" alt="[Image distante bloquée]"';
  });
  out = out.replaceAllMapped(_remoteCssUrlRe, (m) => 'url("$blankPx")');
  return out;
}

DateTime? _dt(MimeMessage m) {
  final c = _dtC[m];
  if (c != null) return c;
  final v = m.decodeDate();
  if (v != null) _dtC[m] = v;
  return v;
}

void _allParts(MimePart p, List<MimePart> out) {
  out.add(p);
  for (final c in p.parts ?? const <MimePart>[]) {
    _allParts(c, out);
  }
}

String _inlineCid(MimeMessage m, String html) {
  if (!html.toLowerCase().contains('cid:')) return html;
  var out = html;
  try {
    final all = <MimePart>[];
    _allParts(m, all);
    for (final p in all) {
      final raw = (p.getHeaderValue('content-id') ?? '')
          .trim()
          .replaceAll(RegExp(r'^<|>$'), '');
      if (raw.isEmpty) continue;
      final data = p.decodeContentBinary();
      if (data == null || data.isEmpty) continue;
      final type = p.mediaType.text;
      final uri =
          'data:${type.startsWith('image/') ? type : 'image/png'};base64,${base64Encode(data)}';
      for (final c in {raw, Uri.encodeComponent(raw)}) {
        out = out.replaceAll(
          RegExp('cid:${RegExp.escape(c)}', caseSensitive: false),
          uri,
        );
      }
    }
  } catch (e) {
    print('inlineCid: $e');
  }
  if (out.toLowerCase().contains('cid:')) {
    print('inlineCid: références cid non résolues dans ce message');
  }
  return out;
}

String _html(MimeMessage m) => _htmlC[m] ??= _inlineCid(
  m,
  _noFixedHeight(m.decodeTextHtmlPart() ?? ''),
);

String _l(List<MailAddress>? l) => (l ?? []).map((a) => a.encode()).join(', ');

String _plain(MimeMessage m) => _plainC[m] ??=
    m.decodeTextPlainPart() ??
        (m.decodeTextHtmlPart() ?? '').replaceAll(RegExp(r'<[^>]*>'), '');

String? _subj(MimeMessage m) {
  final c = _subjC[m];
  if (c != null) return c;
  final v = m.decodeSubject();
  if (v != null) _subjC[m] = v;
  return v;
}

String _who(MimeMessage m) => _whoC[m] ??= (m.from ?? [])
    .map(
      (a) => (a.personalName?.isNotEmpty ?? false) ? a.personalName! : a.email,
)
    .join(', ');
