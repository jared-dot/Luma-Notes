part of 'spatial_editor.dart';

bool _task(_Paragraph p) =>
    const ['checked', 'unchecked'].contains(p.attributes['list']);
bool _done(_Paragraph p) => p.attributes['list'] == 'checked';
int _depth(_Paragraph p) => (p.attributes['indent'] as int?) ?? 0;

class _Group {
  _Group(this.rows, this.index);
  final List<_Paragraph> rows;
  final int index;
  int? total;
  String? key;
  late final Set<_Paragraph> completedRoots = () {
    final roots = <_Paragraph>{};
    for (int i = 0; i < rows.length;) {
      final end = after(i);
      if (rows.getRange(i, end).every(_done)) roots.add(rows[i]);
      i = end;
    }
    return roots;
  }();
  bool completedRoot(_Paragraph p) => completedRoots.contains(p);
  late final int localCount = rows.where(_done).length;
  int get count => total ?? localCount;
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
  String keyFor(_Group g) =>
      '${widget.taskKey}-${g.key ?? widget.groupBase + g.index}';
  bool pref(String key) => widget.preferences?[key] == true;
  void preference(String key, bool value) {
    if (value && widget.focus.hasFocus) {
      final sel = qController.selection;
      for (final h in handles) {
        if (keyFor(h.group) != key || !h.disclosure) continue;
        final rows = h.group.rows;
        if (rows.any(
          (r) => _done(r) && sel.end >= r.start && sel.start <= r.end,
        )) {
          final next = rows.where((r) => !_done(r)).firstOrNull;
          if (next == null) {
            widget.focus.unfocus();
          } else {
            qController.updateSelection(
              TextSelection.collapsed(offset: next.start),
              q.ChangeSource.local,
            );
          }
        }
      }
    }
    widget.savePreference?.call(key, value);
    refreshTasks();
  }

  // The IME uses canonical UTF-16 positions. Reveal a collapsed group
  // before a keyboard edit can delete invisible text or its terminator.
  bool revealTaskRange(int start, int end) {
    final flow = render?.flow;
    if (flow == null || start < 0) return false;
    for (final p in flow.hiddenTasks) {
      if (start <= p.end && end >= p.start) {
        final g = flow.groups[p]!;
        preference(keyFor(g), false);
        return true;
      }
    }
    return false;
  }

  void commitTasks(_Group group, Delta body, int caret) {
    final start = group.rows.first.start, end = group.rows.last.end + 1;
    final change = Delta()
      ..retain(start)
      ..delete(end - start);
    for (final op in body.toList()) {
      change.insert(op.data, op.attributes);
    }
    final next = TextSelection.collapsed(
      offset: caret.clamp(
        0,
        qController.document.length -
            (end - start) +
            body.toList().fold<int>(0, (n, op) => n + op.length!) -
            1,
      ),
    );
    qController.compose(change, next, q.ChangeSource.local);
    // Quill transforms the old offset when composing a replacement.
    qController.updateSelection(next, q.ChangeSource.local);
  }

  void editTask(_Handle h, String action, {_Paragraph? target}) {
    final group = h.group, rows = group.rows, row = h.row;
    final i = rows.indexOf(row);
    if (i < 0 || !identical(render?.flow?.groups[row], group)) return;
    if (action == 'toggle' &&
        !_done(row) &&
        pref(keyFor(group)) &&
        widget.focus.hasFocus) {
      final sel = qController.selection;
      if (sel.end >= row.start && sel.start <= row.end) {
        final next = rows.where((p) => !_done(p) && p != row).firstOrNull;
        if (next == null) {
          widget.focus.unfocus();
        } else {
          qController.updateSelection(
            TextSelection.collapsed(offset: next.start),
            q.ChangeSource.local,
          );
        }
      }
    }
    if (widget.flowTask?.call(action, row.start, target?.start) == true) return;
    if (action == 'toggle') {
      final change = Delta()
        ..retain(row.end)
        ..retain(1, {'list': _done(row) ? 'unchecked' : 'checked'});
      qController.compose(change, qController.selection, q.ChangeSource.local);
      return;
    }
    final edit = _rewrite(
      qController.document.toDelta(),
      qController.document.length,
      group,
      row,
      action,
      pref('tasksTop'),
      target,
    );
    if (edit == null) return;
    final (result, caret) = edit;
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
    final reduced =
        GlassSettings.of(context).reduceMotion ||
        MediaQuery.disableAnimationsOf(context);
    final motion = reduced ? Duration.zero : const Duration(milliseconds: 140);
    return AnimatedPositioned.fromRect(
      duration: motion,
      curve: Curves.easeOutCubic,
      key: ValueKey((h.row.start, h.disclosure)),
      rect: h.rect,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onSecondaryTapUp: (d) => taskMenu(h, d.globalPosition),
        onLongPressStart: (d) => taskMenu(h, d.globalPosition),
        child: h.disclosure
            ? TextButton(
                style: TextButton.styleFrom(
                  padding: EdgeInsets.zero,
                  alignment: AlignmentDirectional.centerStart,
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: () => preference(keyFor(g), !pref(keyFor(g))),
                child: AnimatedSwitcher(
                  duration: motion,
                  child: FittedBox(
                    key: ValueKey((pref(keyFor(g)), g.count)),
                    fit: BoxFit.scaleDown,
                    child: Text(
                      '${pref(keyFor(g)) ? "▸" : "▾"} ${g.count} completed',
                    ),
                  ),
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
                          if (dragTarget != t.row) {
                            dragBefore = t.row.start < h.row.start;
                            dragTarget = t.row;
                            refreshTasks();
                          }
                      }
                    },
                    onPanCancel: () {
                      dragTarget = null;
                      refreshTasks();
                    },
                    onPanEnd: (_) {
                      if (dragTarget != null)
                        editTask(h, 'move', target: dragTarget);
                      dragTarget = null;
                      refreshTasks();
                    },
                    child: AnimatedContainer(
                      duration: motion,
                      decoration: BoxDecoration(
                        border: dragTarget == h.row
                            ? Border(
                                top: dragBefore
                                    ? BorderSide(
                                        color: Theme.of(
                                          context,
                                        ).colorScheme.primary,
                                        width: 2,
                                      )
                                    : BorderSide.none,
                                bottom: dragBefore
                                    ? BorderSide.none
                                    : BorderSide(
                                        color: Theme.of(
                                          context,
                                        ).colorScheme.primary,
                                        width: 2,
                                      ),
                              )
                            : null,
                        color: dragTarget == h.row
                            ? Theme.of(context).colorScheme.primaryContainer
                            : Colors.transparent,
                      ),
                      child: Tooltip(
                        message: 'Drag or open checklist actions',
                        child: SizedBox(
                          width: h.rect.width * 0.42,
                          height: h.rect.height,
                          child: Icon(
                            Icons.drag_indicator,
                            size: 14,
                            color: Theme.of(
                              context,
                            ).colorScheme.onSurface.withValues(alpha: .52),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: Checkbox(
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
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

(Delta, int)? _rewrite(
  Delta source,
  int length,
  _Group group,
  _Paragraph row,
  String action,
  bool top,
  _Paragraph? target,
) {
  final rows = group.rows, i = rows.indexOf(row);

  final result = Delta();
  final order = [...rows];
  var caret = row.start;
  if (target != null) {
    final j = rows.indexOf(target), end = group.after(i);
    if (j < 0 || j >= i && j < end || _depth(target) != _depth(row))
      return null;
    if (rows
        .getRange(math.min(i, j), math.max(i, j))
        .any((e) => _depth(e) < _depth(row)))
      return null;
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

  if (action == 'add' && top) blank();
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
  if (action == 'add' && !top) blank();
  if (result.isEmpty && rows.last.end == length - 1) result.insert('\n');

  return (result, caret);
}

/// Operate on the joined flow, before the existing paginator redistributes
/// its rich runs. Synthetic page terminators never become tasks.
int? editFlowChecklist(
  List stream,
  int offset,
  String action,
  bool top, {
  int? destination,
}) {
  final layout = SpatialTextLayout(
    stream,
    const TextStyle(),
    TextDirection.ltr,
  );
  final rows = layout.paragraphs;
  int locate(int n) => rows.indexWhere((p) => p.start <= n && n <= p.end);
  final index = locate(offset);
  if (index < 0 || !_task(rows[index])) return null;
  var first = index, end = index + 1;
  while (first > 0 &&
      _task(rows[first - 1]) &&
      rows[first - 1].end + 1 == rows[first].start) {
    first--;
  }
  while (end < rows.length &&
      _task(rows[end]) &&
      rows[end - 1].end + 1 == rows[end].start) {
    end++;
  }
  final g = _Group(rows.sublist(first, end), 0);
  final target = destination == null ? null : locate(destination);
  if (target != null && (target < first || target >= end)) return null;
  final source = Delta.fromJson(stream);
  final edit = _rewrite(
    source,
    layout.text.length,
    g,
    rows[index],
    action,
    top,
    target == null ? null : rows[target],
  );
  if (edit == null) return null;
  final before = source.slice(0, g.rows.first.start),
      after = source.slice(g.rows.last.end + 1);
  stream
    ..clear()
    ..addAll(before.toJson())
    ..addAll(edit.$1.toJson())
    ..addAll(after.toJson());
  return edit.$2;
}

/// Count contiguous task runs in a single physical fragment. A soft break
/// between task rows shares a key with the next fragment.
class ChecklistSummary {
  ChecklistSummary(List delta, bool joined) {
    var last = false, first = true;
    final line = StringBuffer();
    final occurrences = <int, int>{};
    var anchor = 0;
    // Local view identity follows the preceding prose, so inserting or
    // deleting an earlier group does not transfer its collapsed state.

    for (final op in delta) {
      final text = op['insert'];
      if (text is! String) {
        line.write(lunaAnchorId(text) ?? 'object');
        continue;
      }
      var from = 0;
      final list = op['attributes']?['list'];
      for (
        var at = text.indexOf('\n');
        at >= 0;
        at = text.indexOf('\n', at + 1)
      ) {
        final task = list == 'checked' || list == 'unchecked';
        if (first) starts = task;
        line.write(text.substring(from, at));
        from = at + 1;
        if (task && !last) {
          counts.add(0);
          final occurrence = occurrences.update(
            anchor,
            (n) => n + 1,
            ifAbsent: () => 0,
          );
          keys.add('g$anchor.$occurrence');
        }
        if (!task && line.isNotEmpty) {
          anchor = line.toString().codeUnits.fold(
            17,
            (a, b) => (a * 31 + b) & 0x7fffffff,
          );
        }
        line.clear();
        if (list == 'checked' &&
            !(joined && identical(op, delta.last) && at == text.length - 1))
          counts.last++;
        first = false;
        last = task;
      }
      if (from < text.length) line.write(text.substring(from));
    }
    ends = last;
  }
  bool starts = false, ends = false;
  final counts = <int>[];
  final keys = <String>[];
}
