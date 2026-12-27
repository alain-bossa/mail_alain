// ignore_for_file: invalid_use_of_protected_member, unused_element, unused_element_parameter
part of '../main.dart';

class MailTag {
  final String id;
  final String label;
  final Color color;
  final double tint; // opacité du fond de la ligne
  const MailTag(this.id, this.label, this.color, [this.tint = 0.08]);

  /// Couleur de fond de la ligne.
  Color get bg => color.withValues(alpha: tint);
}

const List<MailTag> kDefaultTags = [
  MailTag('important', 'Important', Color(0xFFE53935)), // Rouge
  MailTag('todo', 'À faire', Color(0xFF43A047)), // Vert
  MailTag('waiting', 'En attente', Color(0xFFFB8C00)), // Orange
  MailTag('perso', 'Perso', Color(0xFF1E88E5)), // Bleu
  MailTag('later', 'Plus tard', Color(0xFF8E24AA)), // Violet
];

extension _Etiquettes on _HomeState {
  File get _tagsFile => File('$_rootPath${Platform.pathSeparator}etiquettes.json');

  String _tagKey(MimeMessage m) {
    final lf = _lf[m];
    if (lf != null) return 'local:${lf.path}';
    final msgId = (m.getHeaderValue('message-id') ?? '').trim();
    if (msgId.isNotEmpty) return 'mid:$msgId';
    final a = _accOf(m).email;
    final b = box == null ? (_ob[m]?.path ?? '') : box!.path;
    return 'imap:$a|$b|${m.uid ?? m.hashCode}';
  }

  MailTag? _tagOf(MimeMessage m) {
    final id = _mailTags[_tagKey(m)];
    if (id != null) {
      for (final t in kDefaultTags) {
        if (t.id == id) return t;
      }
    }
    return _isJunk(m) ? kJunkTag : null;
  }

  void _loadMailTags() {
    try {
      final raw = jsonDecode(_tagsFile.readAsStringSync());
      if (raw is Map) {
        _mailTags = raw.map(
              (k, v) => MapEntry(k.toString(), v.toString()),
        );
      }
    } catch (_) {}
  }

  void _saveMailTags() {
    try {
      _tagsFile.parent.createSync(recursive: true);
      _tagsFile.writeAsStringSync(jsonEncode(_mailTags));
    } catch (_) {}
  }

  void _setMailTag(MimeMessage m, String? tagId) {
    final key = _tagKey(m);
    setState(() {
      if (tagId == null) {
        _mailTags.remove(key);
      } else {
        _mailTags[key] = tagId;
      }
    });
    _saveMailTags();
  }

  Future<void> _showTagMenu(MimeMessage m, Offset pos) async {
    final currentTagId = _mailTags[_tagKey(m)];
    final sender = _senderKey(m);
    final junkNow = _isJunk(m);
    final selected = await showMenu<String>(
      context: context,
      position: RelativeRect.fromLTRB(pos.dx, pos.dy, pos.dx, pos.dy),
      items: [
        for (final tag in kDefaultTags)
          PopupMenuItem<String>(
            value: tag.id,
            child: Row(
              children: [
                Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    color: tag.color,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 10),
                Text(tag.label),
                if (currentTagId == tag.id) ...[
                  const Spacer(),
                  const Icon(Icons.check, size: 16),
                ],
              ],
            ),
          ),
        if (currentTagId != null) ...[
          const PopupMenuDivider(),
          const PopupMenuItem<String>(
            value: '_clear',
            child: Row(
              children: [
                Icon(Icons.label_off_outlined, size: 18),
                SizedBox(width: 8),
                Text('Retirer l’étiquette'),
              ],
            ),
          ),
        ],
        const PopupMenuDivider(),
        if (sender.isNotEmpty && !junkNow) ...[
          const PopupMenuItem<String>(
            value: '_junk',
            child: Row(
              children: [
                Icon(Icons.block, size: 18, color: Color(0xFFB8860B)),
                SizedBox(width: 8),
                Text('Expéditeur indésirable'),
              ],
            ),
          ),
          if (sender.contains('@'))
            PopupMenuItem<String>(
              value: '_junkdom',
              child: Row(
                children: [
                  const Icon(Icons.domain_disabled_outlined, size: 18, color: Color(0xFFB8860B)),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      'Tout le domaine ${sender.substring(sender.lastIndexOf('@'))}',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
        ],
        if (junkNow)
          const PopupMenuItem<String>(
            value: '_unjunk',
            child: Row(
              children: [
                Icon(Icons.check_circle_outline, size: 18),
                SizedBox(width: 8),
                Text('Retirer des indésirables'),
              ],
            ),
          ),
        const PopupMenuDivider(),
        const PopupMenuItem<String>(
          value: '_eml',
          child: Row(
            children: [
              Icon(Icons.download_outlined, size: 18),
              SizedBox(width: 8),
              Text('Exporter en .eml…'),
            ],
          ),
        ),
      ],
    );
    if (selected == null) return;
    if (selected == '_eml') {
      await _exportEml(m);
      return;
    }
    if (selected == '_junk' || selected == '_junkdom') {
      _markJunk(m, domain: selected == '_junkdom');
      return;
    }
    if (selected == '_unjunk') {
      _unmarkJunk(m);
      return;
    }
    _setMailTag(m, selected == '_clear' ? null : selected);
  }

  Widget _tagBadge(MailTag tag) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
    decoration: BoxDecoration(
      color: tag.color,
      borderRadius: BorderRadius.circular(4),
    ),
    child: Text(
      tag.label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(
        color: Colors.white,
        fontSize: 10,
        fontWeight: FontWeight.w600,
      ),
    ),
  );
}
