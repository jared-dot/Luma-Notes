part of 'spatial_editor.dart';

bool _task(_Paragraph p) =>
    const ['checked', 'unchecked'].contains(p.attributes['list']);
bool _done(_Paragraph p) => p.attributes['list'] == 'checked';
int _depth(_Paragraph p) => (p.attributes['indent'] as int?) ?? 0;

class _Group {
  _Group(this.rows, this.index);
  final List<_Paragraph> rows;
  final int index;
  int get count => rows.where(_done).length;
  int after(int i) {
    var j = i + 1;
    while (j < rows.length && _depth(rows[j]) > _depth(rows[i])) {
      j++;
    }
    return j;
  }

  // Stable partition siblings only. A pending child keeps its parent visible.
  Iterable<_Paragraph> visible(
    int first,
    int end,
    bool bottom,
    bool hide,
  ) sync* {
    final pending = <_Paragraph>[], finished = <_Paragraph>[];
    for (var i = first; i < end;) {
      final next = after(i);
      final complete = rows.getRange(i, next).every(_done);
      if (!hide || !complete) {
        final target = complete && bottom ? finished : pending;
        target.add(rows[i]);
        if (next > i + 1) target.addAll(visible(i + 1, next, bottom, hide));
      }
      i = next;
    }
    yield* pending;
    yield* finished;
  }
}

typedef _Handle = ({Rect rect, _Group group, _Paragraph row, bool disclosure});

extension _ChecklistControls on _SpatialPageEditorState {
  String keyFor(_Group g) => '${widget.taskKey}-${g.index}';
  bool pref(String key) => widget.preferences?[key] == true;
  void preference(String key, bool value) {
    widget.savePreference?.call(key, value);
    refreshTasks();
  }

  void commitTasks(_Group group, Delta body, int caret) {
    final start = group.rows.first.start, end = group.rows.last.end + 1;
    final change = Delta()
      ..retain(start)
      ..delete(end - start);
    for (final op in body.toList()) {
      change.insert(op.data, op.attributes);
    }
    qController.compose(
      change,
      TextSelection.collapsed(
        offset: caret.clamp(
          0,
          qController.document.length -
              (end - start) +
              body.toList().fold<int>(0, (n, op) => n + op.length!) -
              1,
        ),
      ),
      q.ChangeSource.local,
    );
  }

  void editTask(_Handle h, String action, {_Paragraph? target}) {
    final group = h.group, rows = group.rows, row = h.row;
    final i = rows.indexOf(row);
    if (i < 0 || !identical(render?.flow?.groups[row], group)) return;
    final source = qController.document.toDelta();
    final result = Delta();
    final order = [...rows];
    var caret = row.start;
    if (target != null) {
      final j = rows.indexOf(target), end = group.after(i);
      if (j < 0 || j >= i && j < end || _depth(target) != _depth(row)) return;
      if (rows
          .getRange(math.min(i, j), math.max(i, j))
          .any((e) => _depth(e) < _depth(row)))
        return;
      final dest = j < i ? j : group.after(j) - (end - i);
      order
        ..removeRange(i, end)
        ..insertAll(dest, rows.sublist(i, end));
    }
    void blank() {
      caret =
          rows.first.start +
          result.toList().fold<int>(0, (n, op) => n + op.length!);
      result.insert('\n', {'list': 'unchecked'});
    }

    if (action == 'add' && pref('tasksTop')) blank();
    var removedDepth = 0;
    final removed = <int>[];
    for (final p in order) {
      removed.removeWhere((depth) => depth >= _depth(p));
      if (action == 'delete' && _done(p)) {
        removed.add(_depth(p));
        continue;
      }
      if (identical(p, row))
        caret =
            rows.first.start +
            result.toList().fold<int>(0, (n, op) => n + op.length!);
      for (final op in source.slice(p.start, p.end).toList()) {
        result.insert(op.data, op.attributes);
      }
      final attrs = Map<String, dynamic>.from(p.attributes);
      if (action == 'reset' || action == 'toggle' && identical(p, row)) {
        attrs['list'] = action == 'reset' || _done(p) ? 'unchecked' : 'checked';
      }
      removedDepth = removed.length;
      var depth = _depth(p) - removedDepth;
      if ((action == 'indent' || action == 'outdent') &&
          p.start >= row.start &&
          p.start < rows[group.after(i) - 1].end + 1) {
        depth += action == 'indent' ? 1 : -1;
      }
      if (depth <= 0) {
        attrs.remove('indent');
      } else {
        attrs['indent'] = depth;
      }
      result.insert('\n', attrs);
    }
    if (action == 'add' && !pref('tasksTop')) blank();
    if (result.isEmpty && rows.last.end == qController.document.length - 1)
      result.insert('\n');
    commitTasks(group, result, caret);
    if (action == 'add') widget.focus.requestFocus();
  }

  Future<void> taskMenu(_Handle h, Offset pos) async {
    final g = h.group, i = g.rows.indexOf(h.row);
    final options = {
      'add': 'Add item',
      if (i > 0 && _depth(g.rows[i - 1]) >= _depth(h.row) && _depth(h.row) < 8)
        'indent': 'Indent',
      if (_depth(h.row) > 0) 'outdent': 'Outdent',
      if (g.count > 0) ...{
        'hide': pref(keyFor(g)) ? 'Show completed' : 'Hide completed',
        'reset': 'Uncheck all',
        'delete': 'Delete completed',
      },
      'order': pref('tasksKeep')
          ? 'Move completed to bottom'
          : 'Keep original order',
      'placement': pref('tasksTop') ? 'Add at bottom' : 'Add at top',
    };
    final action = await showLunaPopup<String>(
      context,
      pos & const Size(1, 1),
      (c, _) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final e in options.entries)
            ListTile(
              dense: true,
              title: Text(e.value),
              onTap: () => Navigator.pop(c, e.key),
            ),
        ],
      ),
    );
    if (!mounted || action == null) return;
    final key = {
      'hide': keyFor(g),
      'order': 'tasksKeep',
      'placement': 'tasksTop',
    }[action];
    if (key != null) {
      preference(key, !pref(key));
      return;
    }
    if (action == 'delete') {
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => LunaAlertDialog(
          title: Text('Delete ${g.count} completed items?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Delete'),
            ),
          ],
        ),
      );
      if (ok != true || !mounted) return;
    }
    editTask(h, action);
  }

  Widget control(_Handle h) {
    final g = h.group;
    return Positioned.fromRect(
      rect: h.rect,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onSecondaryTapUp: (d) => taskMenu(h, d.globalPosition),
        onLongPressStart: (d) => taskMenu(h, d.globalPosition),
        child: h.disclosure
            ? TextButton(
                style: TextButton.styleFrom(padding: EdgeInsets.zero),
                onPressed: () => preference(keyFor(g), !pref(keyFor(g))),
                child: Text(
                  '${pref(keyFor(g)) ? "▸" : "▾"} ${g.count} completed',
                ),
              )
            : Row(
                children: [
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapUp: (d) => taskMenu(h, d.globalPosition),
                    onPanStart: (_) {
                      dragTarget = null;
                    },
                    onPanUpdate: (d) {
                      final r = render;
                      if (r == null) return;
                      final y = r.globalToLocal(d.globalPosition).dy;
                      for (final t in handles) {
                        if (!t.disclosure &&
                            t.group == g &&
                            y >= t.rect.top &&
                            y < t.rect.bottom)
                          dragTarget = t.row;
                      }
                    },
                    onPanEnd: (_) {
                      if (dragTarget != null)
                        editTask(h, 'move', target: dragTarget);
                      dragTarget = null;
                    },
                    child: const Tooltip(
                      message: 'Drag or open checklist actions',
                      child: SizedBox(
                        width: 24,
                        height: 30,
                        child: Icon(Icons.drag_indicator, size: 17),
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 30,
                    child: Checkbox(
                      semanticLabel: 'Checklist item',
                      value: _done(h.row),
                      onChanged: (_) => editTask(h, 'toggle'),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}
