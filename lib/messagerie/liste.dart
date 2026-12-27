// ignore_for_file: invalid_use_of_protected_member, unused_element, unused_element_parameter
part of '../main.dart';

const _wd = [
  'lundi',
  'mardi',
  'mercredi',
  'jeudi',
  'vendredi',
  'samedi',
  'dimanche',
];

extension _Liste on _HomeState {
  Widget _buildMail(BuildContext context) {
    final currentFull = full;
    final rawHtml = currentFull != null ? _html(currentFull) : '';
    final sender = currentFull != null ? _senderKey(currentFull) : '';
    final msgKey = currentFull != null ? _msgRemoteKey(currentFull) : '';
    final hasRemote = currentFull != null && _hasRemoteImages(rawHtml);
    final allowedRemote = !hasRemote ||
        local != null ||
        _allowRemoteOnce.contains(msgKey) ||
        (sender.isNotEmpty && _allowedRemoteSenders.contains(sender));
    final htmlToShow = currentFull != null
        ? _sanitizeRemoteImages(rawHtml, allowRemote: allowedRemote)
        : '';
    final cs = Theme.of(context).colorScheme;
    final narrow = _narrow;
    final zoomable = Platform.isAndroid || Platform.isIOS;
    final reader = narrow && reading && sel != null;
    final shown = msgs.where((m) {
      final matchQuery = q.isEmpty ||
          (_subj(m) ?? '').toLowerCase().contains(q) ||
          _who(m).toLowerCase().contains(q);
      if (!matchQuery) return false;
      if (_tagFilter == null) return true;
      if (_tagFilter == '_junk') return _isJunk(m);
      return _mailTags[_tagKey(m)] == _tagFilter;
    }).toList();
    if (listMode == 'table') {
      int cmp(MimeMessage a, MimeMessage b) {
        final r = sortBy == 'subj'
            ? (_subj(a) ?? '').toLowerCase().compareTo(
          (_subj(b) ?? '').toLowerCase(),
        )
            : sortBy == 'who'
            ? _who(a).toLowerCase().compareTo(_who(b).toLowerCase())
            : (_dt(a) ?? DateTime(0)).compareTo(_dt(b) ?? DateTime(0));
        return sortAsc ? r : -r;
      }

      shown.sort(cmp);
    }
    _view = shown;
    return Column(
      children: [
        Container(
          width: double.infinity,
          color: cs.primaryContainer.withOpacity(.5),
          padding: const EdgeInsets.all(8),
          child: _toolbar(narrow, [
            if (reader)
              IconButton(
                tooltip: 'Retour à la liste',
                icon: const Icon(Icons.arrow_back),
                onPressed: () => setState(() => reading = false),
              )
            else ...[
              IconButton(
                tooltip: sideOpen
                    ? 'Masquer les dossiers'
                    : 'Afficher les dossiers',
                icon: Icon(sideOpen ? Icons.menu_open : Icons.menu),
                onPressed: () => setState(() => sideOpen = !sideOpen),
              ),
              if (narrow) ...[
                IconButton(
                  tooltip: 'Nouveau message',
                  icon: const Icon(Icons.edit),
                  onPressed: () => _compose(),
                ),
                IconButton(
                  tooltip: 'Relever',
                  icon: const Icon(Icons.refresh),
                  onPressed: busy ? null : _relever,
                ),
              ] else ...[
                FilledButton.icon(
                  onPressed: () => _compose(),
                  icon: const Icon(Icons.edit),
                  label: const Text('Nouveau message'),
                ),
                const SizedBox(width: 6),
                TextButton.icon(
                  onPressed: busy ? null : _relever,
                  icon: const Icon(Icons.refresh, size: 18),
                  label: const Text('Relever'),
                ),
                const SizedBox(width: 4),
              ],
            ],
            if (!narrow || reader) ...[
              TextButton(
                onPressed: full == null || _marked.length > 1
                    ? null
                    : () => _reply(false),
                child: const Text('Répondre'),
              ),
              TextButton(
                onPressed: full == null || _marked.length > 1
                    ? null
                    : () => _reply(true),
                child: const Text('Répondre à tous'),
              ),
              TextButton(
                onPressed: full == null || _marked.length > 1 ? null : _forward,
                child: const Text('Transférer'),
              ),
              Container(
                width: 1,
                height: 22,
                margin: const EdgeInsets.symmetric(horizontal: 6),
                color: cs.outlineVariant,
              ),
              TextButton(
                style: TextButton.styleFrom(
                  foregroundColor: Colors.red.shade700,
                  disabledForegroundColor: Colors.red.shade700.withValues(alpha: 0.38),
                ),
                onPressed: _targets.isEmpty ? null : _delete,
                child: const Text('Supprimer'),
              ),
              TextButton(
                onPressed: sel == null || local != null
                    ? null
                    : () => _flag(false),
                child: const Text('Lu / non lu'),
              ),
              TextButton(
                onPressed: sel == null || local != null
                    ? null
                    : () => _flag(true),
                child: const Text('Indicateur'),
              ),
              PopupMenuButton<Mailbox>(
                enabled: sel != null && local == null,
                onSelected: _move,
                itemBuilder: (_) => [
                  for (final b in folders[sel == null ? acc : _accOf(sel!)] ??
                      <Mailbox>[])
                    PopupMenuItem(value: b, child: Text(b.name)),
                ],
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  child: Text(
                    'Déplacer',
                    style: TextStyle(
                      color: sel == null
                          ? Theme.of(context).disabledColor
                          : cs.primary,
                    ),
                  ),
                ),
              ),
              PopupMenuButton<String>(
                enabled: full != null,
                onSelected: (v) {
                  if (v == '*') {
                    setState(() => fileMove = !fileMove);
                  } else {
                    _fileTo(Directory(v));
                  }
                },
                itemBuilder: (_) => [
                  CheckedPopupMenuItem<String>(
                    value: '*',
                    checked: fileMove,
                    child: const Text('Retirer l’original après classement'),
                  ),
                  const PopupMenuDivider(),
                  if (lroot != null)
                    for (final e in _flat(lroot!))
                      PopupMenuItem<String>(
                        value: e.value.path,
                        child: Text(e.key),
                      ),
                  if (lroot == null || lroot!.kids.isEmpty)
                    const PopupMenuItem<String>(
                      enabled: false,
                      value: '',
                      child: Text('Créez d’abord un dossier local'),
                    ),
                ],
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  child: Text(
                    'Classer sur le PC',
                    style: TextStyle(
                      color: full == null
                          ? Theme.of(context).disabledColor
                          : cs.primary,
                    ),
                  ),
                ),
              ),
              if (box?.isDrafts == true && full != null)
                TextButton(
                  onPressed: () => _compose(
                    fromDraft: true,
                    to: (full!.to ?? []).map((a) => a.email).join(', '),
                    cc: (full!.cc ?? []).map((a) => a.email).join(', '),
                    subj: _subj(full!) ?? '',
                    body: _plain(full!),
                  ),
                  child: const Text('Modifier le brouillon'),
                ),
              if (_marked.length > 1)
                Chip(
                  label: Text('${_marked.length} messages sélectionnés'),
                  visualDensity: VisualDensity.compact,
                  onDeleted: () => setState(() => _marked.clear()),
                  deleteButtonTooltipMessage: 'Désélectionner',
                ),
            ],
            if (!reader) ...[
              const SizedBox(width: 12),
              SizedBox(
                width: narrow ? 150 : 240,
                child: TextField(
                  onChanged: (v) => setState(() => q = v.toLowerCase()),
                  decoration: const InputDecoration(
                    hintText: 'Rechercher',
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              PopupMenuButton<String>(
                tooltip: 'Filtrer par étiquette',
                initialValue: _tagFilter ?? '_all',
                onSelected: (v) =>
                    setState(() => _tagFilter = v == '_all' ? null : v),
                itemBuilder: (_) => [
                  const PopupMenuItem<String>(
                    value: '_all',
                    child: Text('Toutes les étiquettes'),
                  ),
                  PopupMenuItem<String>(
                    value: '_junk',
                    child: Row(
                      children: [
                        Container(
                          width: 10,
                          height: 10,
                          decoration: const BoxDecoration(
                            color: Color(0xFFB8860B),
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text('Indésirables (${msgs.where(_isJunk).length})'),
                      ],
                    ),
                  ),
                  const PopupMenuDivider(),
                  for (final tag in kDefaultTags)
                    PopupMenuItem<String>(
                      value: tag.id,
                      child: Row(
                        children: [
                          Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                              color: tag.color,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(tag.label),
                        ],
                      ),
                    ),
                ],
                child: Chip(
                  visualDensity: VisualDensity.compact,
                  avatar: Icon(
                    Icons.label_outline,
                    size: 16,
                    color: _tagFilter == null
                        ? cs.onSurfaceVariant
                        : _filterTag?.color,
                  ),
                  label: Text(
                    _tagFilter == null
                        ? 'Étiquettes'
                        : (_filterTag?.label ?? 'Étiquettes'),
                  ),
                ),
              ),
              if (_tagFilter == '_junk' && shown.isNotEmpty) ...[
                const SizedBox(width: 6),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: cs.error,
                    foregroundColor: cs.onError,
                  ),
                  onPressed: busy ? null : () => _deleteJunk(shown),
                  icon: const Icon(Icons.delete_sweep_outlined, size: 18),
                  label: Text('Supprimer les ${shown.length}'),
                ),
              ],
            ],
          ]),
        ),
        Container(height: 2, color: cs.primary),
        if (busy) const LinearProgressIndicator(minHeight: 2),
        Expanded(
          child: Row(
            children: [
              if (sideOpen && !reader) ...[
                SizedBox(
                  width: sideW.clamp(
                    140.0,
                    MediaQuery.sizeOf(context).width * .8,
                  ),
                  child: Material(
                    color: cs.secondaryContainer.withOpacity(.25),
                    child: ListView(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      children: _sidebar(cs),
                    ),
                  ),
                ),
                MouseRegion(
                  cursor: SystemMouseCursors.resizeColumn,
                  child: GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    onHorizontalDragUpdate: (d) => setState(
                          () => sideW = (sideW + d.delta.dx).clamp(
                        140.0,
                        MediaQuery.sizeOf(context).width * .8,
                      ),
                    ),
                    child: Container(
                      width: 16,
                      alignment: Alignment.center,
                      child: Container(width: 5, color: cs.outlineVariant),
                    ),
                  ),
                ),
              ],
              Expanded(
                child: LayoutBuilder(
                  builder: (ctx, c) => Column(
                    children: [
                      Offstage(
                          offstage: reader,
                          child: SizedBox(
                            height: narrow ? c.maxHeight : c.maxHeight * frac,
                            child: Column(
                              children: [
                                if (listMode == 'table') _tableHead(cs, c.maxWidth < 600),
                                Expanded(
                                  child: shown.isEmpty
                                      ? const Center(
                                    child: Text(
                                      'Aucun message dans ce dossier.',
                                    ),
                                  )
                                      : ListView.builder(
                                    itemCount: shown.length,
                                    itemBuilder: (_, i) {
                                      final m = shown[i];
                                      final tag = _tagOf(m);
                                      return _drag(
                                        m,
                                        _CtxArea(
                                          onMenu: (p) => _showTagMenu(m, p),
                                          child: () {
                                            if (listMode == 'short') {
                                              return _shortRow(m, cs, tag);
                                            }
                                            if (listMode == 'table') {
                                              return _tableRow(m, cs, tag, c.maxWidth < 600);
                                            }
                                            return Container(
                                              decoration: BoxDecoration(
                                                border: Border(
                                                  left: BorderSide(
                                                    color: tag?.color ??
                                                        Colors.transparent,
                                                    width: 4,
                                                  ),
                                                ),
                                                color: tag?.bg,
                                              ),
                                              child: ListTile(
                                                dense: true,
                                                selected: _isSel(m),
                                                leading: Icon(
                                                  Icons.circle,
                                                  size: 9,
                                                  color: m.isSeen
                                                      ? Colors.transparent
                                                      : cs.primary,
                                                ),
                                                title: Text(
                                                  _subj(m) ?? '(sans objet)',
                                                  maxLines: 1,
                                                  overflow:
                                                  TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    fontWeight: m.isSeen
                                                        ? null
                                                        : FontWeight.bold,
                                                  ),
                                                ),
                                                subtitle: Text(
                                                  unified
                                                      ? '${_who(m)}  ·  ${_oa[m]?.name ?? ''}'
                                                      : _who(m),
                                                  maxLines: 1,
                                                  overflow:
                                                  TextOverflow.ellipsis,
                                                ),
                                                trailing: Row(
                                                  mainAxisSize:
                                                  MainAxisSize.min,
                                                  children: [
                                                    if (tag != null) ...[
                                                      _tagBadge(tag),
                                                      const SizedBox(
                                                        width: 6,
                                                      ),
                                                    ],
                                                    if (m.isFlagged)
                                                      const Icon(
                                                        Icons.flag,
                                                        size: 14,
                                                        color:
                                                        Colors.deepOrange,
                                                      ),
                                                    const SizedBox(width: 4),
                                                    Text(_fmt(_dt(m))),
                                                  ],
                                                ),
                                                onTap: () => _click(m),
                                              ),
                                            );
                                          }(),
                                        ),
                                      );
                                    },
                                  ),
                                ),
                              ],
                            ),
                          )),
                      if (!narrow) MouseRegion(
                        cursor: SystemMouseCursors.resizeRow,
                        child: GestureDetector(
                          onVerticalDragUpdate: (d) => setState(
                                () => frac = ((frac * c.maxHeight + d.delta.dy) /
                                c.maxHeight)
                                .clamp(.15, .85),
                          ),
                          child: Container(height: 7, color: cs.outlineVariant),
                        ),
                      ),
                      if (!narrow || reader) Expanded(
                        child: currentFull == null
                            ? (narrow && sel != null
                            ? const Center(child: CircularProgressIndicator())
                            : const Center(
                          child: Text(
                            'Sélectionnez un message pour le lire.',
                          ),
                        ))
                            : _PinchZoom(
                            enabled: zoomable,
                            builder: (ctx, zoom, physics) => SingleChildScrollView(
                              physics: physics,
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _subj(currentFull) ?? '(sans objet)',
                                    style: Theme.of(
                                      context,
                                    ).textTheme.titleLarge,
                                  ),
                                  const SizedBox(height: 6),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          'De : ${_l(currentFull.from)}',
                                        ),
                                      ),
                                      _addContactsButton(currentFull, 'De'),
                                    ],
                                  ),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text('À : ${_l(currentFull.to)}'),
                                      ),
                                      _addContactsButton(currentFull, 'À'),
                                    ],
                                  ),
                                  if ((currentFull.cc ?? []).isNotEmpty)
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text('Cc : ${_l(currentFull.cc)}'),
                                        ),
                                        _addContactsButton(currentFull, 'Cc'),
                                      ],
                                    ),
                                  Text(
                                    _fmt(_dt(currentFull)),
                                    style: TextStyle(color: cs.outline),
                                  ),
                                  const Divider(height: 24),
                                  _attachments(),
                                  if (hasRemote && !allowedRemote)
                                    Container(
                                      margin:
                                      const EdgeInsets.only(bottom: 12),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 8,
                                      ),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFFFF3A1),
                                        border: Border.all(
                                          color: const Color(0xFFD4B106),
                                        ),
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: Row(
                                        children: [
                                          const Icon(
                                            Icons.image_not_supported_outlined,
                                            size: 18,
                                            color: Colors.black87,
                                          ),
                                          const SizedBox(width: 8),
                                          const Expanded(
                                            child: Text(
                                              'Pour protéger votre vie privée, l’application a bloqué l’affichage du contenu distant dans ce message.',
                                              style: TextStyle(
                                                color: Colors.black87,
                                                fontSize: 13,
                                              ),
                                            ),
                                          ),
                                          PopupMenuButton<String>(
                                            onSelected: (v) {
                                              if (v == 'once') {
                                                setState(
                                                      () => _allowRemoteOnce
                                                      .add(msgKey),
                                                );
                                              } else if (v == 'sender' &&
                                                  sender.isNotEmpty) {
                                                setState(
                                                      () => _allowedRemoteSenders
                                                      .add(sender),
                                                );
                                                _saveRemoteAllowlist();
                                              }
                                            },
                                            itemBuilder: (_) => [
                                              const PopupMenuItem(
                                                value: 'once',
                                                child: Text(
                                                  'Afficher le contenu distant',
                                                ),
                                              ),
                                              if (sender.isNotEmpty)
                                                PopupMenuItem(
                                                  value: 'sender',
                                                  child: Text(
                                                    'Toujours autoriser pour $sender',
                                                  ),
                                                ),
                                            ],
                                            child: Container(
                                              padding:
                                              const EdgeInsets.symmetric(
                                                horizontal: 10,
                                                vertical: 4,
                                              ),
                                              decoration: BoxDecoration(
                                                color: Colors.white,
                                                border: Border.all(
                                                  color: Colors.black38,
                                                ),
                                                borderRadius:
                                                BorderRadius.circular(3),
                                              ),
                                              child: const Row(
                                                mainAxisSize:
                                                MainAxisSize.min,
                                                children: [
                                                  Text(
                                                    'Options',
                                                    style: TextStyle(
                                                      color: Colors.black87,
                                                    ),
                                                  ),
                                                  Icon(
                                                    Icons.arrow_drop_down,
                                                    size: 18,
                                                    color: Colors.black87,
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  _ZoomBox(zoom: zoom, enabled: zoomable, child: SelectionArea(
                                    child: htmlToShow.isNotEmpty
                                        ? HtmlWidget(
                                      htmlToShow,
                                      key: ValueKey(
                                        Object.hash(
                                          currentFull,
                                          currentFull.uid,
                                          currentFull.getHeaderValue(
                                            'message-id',
                                          ),
                                          allowedRemote,
                                        ),
                                      ),
                                      onTapUrl: (url) => _openUrl(url),
                                    )
                                        : SelectableText(
                                      _plain(currentFull),
                                    ),
                                  )),
                                ],
                              ),
                            )),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _toolbar(bool narrow, List<Widget> kids) => narrow
      ? SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: Row(children: kids),
  )
      : Wrap(
    spacing: 4,
    runSpacing: 4,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: kids,
  );

  String _dfull(DateTime? d) {
    if (d == null) return '';
    String t(int v) => v.toString().padLeft(2, '0');
    return '${_wd[d.weekday - 1]} ${t(d.day)}/${t(d.month)}/${d.year}, ${t(d.hour)}:${t(d.minute)}';
  }

  String _names(List<MailAddress>? l) => (l ?? [])
      .map(
        (a) =>
    (a.personalName?.isNotEmpty ?? false) ? a.personalName! : a.email,
  )
      .join(', ');

  Widget _shortRow(MimeMessage m, ColorScheme cs, MailTag? tag) => InkWell(
    onTap: () => _click(m),
    child: Container(
      height: 30,
      decoration: BoxDecoration(
        border: Border(
          left: BorderSide(
            color: tag?.color ?? Colors.transparent,
            width: 4,
          ),
        ),
        color: _isSel(m)
            ? cs.secondaryContainer.withOpacity(.6)
            : tag?.bg,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        children: [
          SizedBox(
            width: 16,
            child: Icon(
              Icons.circle,
              size: 8,
              color: m.isSeen ? Colors.transparent : cs.primary,
            ),
          ),
          Expanded(
            child: Text(
              _subj(m) ?? '(sans objet)',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontWeight: m.isSeen ? null : FontWeight.bold,
              ),
            ),
          ),
          if (tag != null) ...[
            _tagBadge(tag),
            const SizedBox(width: 6),
          ],
          if (m.isFlagged)
            const Icon(Icons.flag, size: 14, color: Colors.deepOrange),
        ],
      ),
    ),
  );

  Widget _tableHead(ColorScheme cs, bool tight) {
    Widget h(String label, String key, {int flex = 1, double? w}) {
      final t = InkWell(
        onTap: () => setState(() {
          if (sortBy == key) {
            sortAsc = !sortAsc;
          } else {
            sortBy = key;
            sortAsc = key != 'date';
          }
        }),
        child: Row(
          children: [
            Flexible(
              child: Text(
                label,
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (sortBy == key)
              Icon(
                sortAsc ? Icons.arrow_drop_up : Icons.arrow_drop_down,
                size: 18,
              ),
          ],
        ),
      );
      return w != null
          ? SizedBox(width: w, child: t)
          : Expanded(flex: flex, child: t);
    }

    return Container(
      height: 30,
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest.withOpacity(.5),
        border: Border(bottom: BorderSide(color: cs.outlineVariant)),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 34,
            child: Icon(Icons.star_border, size: 16, color: cs.outline),
          ),
          SizedBox(
            width: 26,
            child: Icon(Icons.attach_file, size: 16, color: cs.outline),
          ),
          h('Sujet', 'subj', flex: tight ? 1 : 5),
          h('Correspondants', 'who', flex: tight ? 1 : 3),
          if (tight) h('Date', 'date', flex: 1) else h('Date', 'date', w: 210),
        ],
      ),
    );
  }

  Widget _tableRow(MimeMessage m, ColorScheme cs, MailTag? tag, bool tight) {
    final out = box?.isSent == true || box?.isDrafts == true;
    final st = TextStyle(
      fontWeight: m.isSeen ? null : FontWeight.bold,
      color: m.isSeen ? null : cs.primary,
    );
    return InkWell(
      onTap: () => _click(m),
      child: Container(
        height: 28,
        decoration: BoxDecoration(
          border: Border(
            left: BorderSide(color: tag?.color ?? Colors.transparent, width: 4),
          ),
          color: _isSel(m)
              ? cs.surfaceContainerHighest
              : tag?.bg,
        ),
        child: Row(
          children: [
            SizedBox(
              width: 34,
              child: IconButton(
                padding: EdgeInsets.zero,
                iconSize: 18,
                tooltip: 'Indicateur',
                icon: Icon(
                  m.isFlagged ? Icons.star : Icons.star_border,
                  color: m.isFlagged ? Colors.amber.shade700 : cs.outline,
                ),
                onPressed: () => _toggleFlag(m),
              ),
            ),
            SizedBox(
              width: 26,
              child: _att(m)
                  ? Icon(Icons.attach_file, size: 16, color: cs.outline)
                  : null,
            ),
            Expanded(
              flex: tight ? 1 : 5,
              child: Row(
                children: [
                  Flexible(
                    child: Text(
                      _subj(m) ?? '(sans objet)',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: st,
                    ),
                  ),
                  if (tag != null && !tight) ...[
                    const SizedBox(width: 6),
                    _tagBadge(tag),
                  ],
                ],
              ),
            ),
            Expanded(
              flex: tight ? 1 : 3,
              child: Text(
                out ? _names(m.to) : _who(m),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: st,
              ),
            ),
            if (tight)
              Expanded(
                child: Text(
                  _fmt(_dt(m)),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: st,
                ),
              )
            else
              SizedBox(
                width: 210,
                child: Text(
                  _dfull(_dt(m)),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: st,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Zoom au pincement (deux doigts) sur le contenu d'un message, mobile uniquement.
/// Le niveau de zoom est conservé d'un message à l'autre tant que l'appli reste ouverte.
class _PinchZoom extends StatefulWidget {
  final bool enabled;
  final Widget Function(BuildContext context, double zoom, ScrollPhysics? physics)
  builder;
  const _PinchZoom({required this.enabled, required this.builder});

  @override
  State<_PinchZoom> createState() => _PinchZoomState();
}

class _PinchZoomState extends State<_PinchZoom> {
  static double _last = 1.0;
  double zoom = _last;
  final _pts = <int, Offset>{};
  double _d0 = 0, _z0 = 1;

  bool get _pinching => _pts.length >= 2;

  double _dist() {
    final p = _pts.values.take(2).toList();
    return (p[0] - p[1]).distance;
  }

  void _down(PointerDownEvent e) {
    _pts[e.pointer] = e.position;
    if (_pts.length == 2) {
      _d0 = _dist();
      _z0 = zoom;
      setState(() {}); // bloque le défilement pendant le pincement
    }
  }

  void _move(PointerMoveEvent e) {
    if (!_pts.containsKey(e.pointer)) return;
    _pts[e.pointer] = e.position;
    if (_pts.length >= 2 && _d0 > 0) {
      final z = (_z0 * _dist() / _d0).clamp(.5, 3.0);
      if ((z - zoom).abs() > .005) {
        setState(() {
          zoom = z;
          _last = z;
        });
      }
    }
  }

  void _up(PointerEvent e) {
    final was = _pinching;
    _pts.remove(e.pointer);
    if (_pts.length == 2) {
      _d0 = _dist();
      _z0 = zoom;
    }
    if (was && !_pinching) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return widget.builder(context, 1.0, null);
    return Stack(
      children: [
        Positioned.fill(
          child: Listener(
            behavior: HitTestBehavior.translucent,
            onPointerDown: _down,
            onPointerMove: _move,
            onPointerUp: _up,
            onPointerCancel: _up,
            child: widget.builder(
              context,
              zoom,
              _pinching ? const NeverScrollableScrollPhysics() : null,
            ),
          ),
        ),
        if ((zoom - 1).abs() > .02)
          Positioned(
            right: 12,
            bottom: 12,
            child: FilledButton.tonalIcon(
              onPressed: () => setState(() {
                zoom = 1;
                _last = 1;
              }),
              icon: const Icon(Icons.zoom_out_map, size: 18),
              label: Text('${(zoom * 100).round()} %'),
            ),
          ),
      ],
    );
  }
}

/// Met le contenu en page à la largeur / zoom, puis l'agrandit pour remplir la largeur.
class _ZoomBox extends StatelessWidget {
  final double zoom;
  final bool enabled;
  final Widget child;
  const _ZoomBox({required this.zoom, required this.enabled, required this.child});

  @override
  Widget build(BuildContext context) {
    if (!enabled) return child;
    return LayoutBuilder(
      builder: (_, c) => SizedBox(
        width: c.maxWidth,
        child: FittedBox(
          fit: BoxFit.fitWidth,
          alignment: Alignment.topLeft,
          child: SizedBox(width: c.maxWidth / zoom, child: child),
        ),
      ),
    );
  }
}


/// Menu contextuel : clic droit à la souris, appui long au doigt ou au stylet.
/// L'appui long est volontairement ignoré pour la souris : un clic un peu lent
/// ne doit pas ouvrir le menu à la place de sélectionner le message.
class _CtxArea extends StatelessWidget {
  final void Function(Offset globalPosition) onMenu;
  final Widget child;
  const _CtxArea({required this.onMenu, required this.child});

  @override
  Widget build(BuildContext context) => GestureDetector(
    onSecondaryTapDown: (d) => onMenu(d.globalPosition),
    child: RawGestureDetector(
      gestures: {
        LongPressGestureRecognizer:
        GestureRecognizerFactoryWithHandlers<LongPressGestureRecognizer>(
              () => LongPressGestureRecognizer(
            supportedDevices: const {
              PointerDeviceKind.touch,
              PointerDeviceKind.stylus,
              PointerDeviceKind.invertedStylus,
            },
          ),
              (r) => r.onLongPressStart = (d) => onMenu(d.globalPosition),
        ),
      },
      child: child,
    ),
  );
}
