import 'dart:convert';
import 'creative_board_model.dart';

/// One command stack per board. Workspace commands record only records that
/// actually changed; unrelated boards are never restored from an old snapshot.
class BoardHistory {
  final _undo=<String,List<_BoardCommand>>{};
  final _redo=<String,List<_BoardCommand>>{};
  bool canUndo(String id)=>_undo[id]?.isNotEmpty==true;
  bool canRedo(String id)=>_redo[id]?.isNotEmpty==true;
  void _record(String id,_BoardCommand command){
    final stack=_undo.putIfAbsent(id,()=>[]);stack.add(command);
    if(stack.length>40)stack.removeAt(0);
    _redo.remove(id);
  }
  void recordAppend(String id,CreativeCard card){
    _record(id,_AppendInk(id,jsonEncode(card.toJson())));
  }
  void recordChange(String id,String before,CreativeStore after){
    final old=CreativeStore.decode(before);
    final a={for(final b in old.boards)b.id:jsonEncode(b.toJson())};
    final b={for(final b in after.boards)b.id:jsonEncode(b.toJson())};
    final changed={...a.keys,...b.keys}.where((k)=>a[k]!=b[k]).toList();
    final pa={for(final k in changed)k:a[k]},pb={for(final k in changed)k:b[k]};
    final oldPresets=jsonEncode(old.presets),newPresets=jsonEncode(after.presets);
    final oldTemplates=jsonEncode(old.templates),newTemplates=jsonEncode(after.templates);
    if(changed.isEmpty&&oldPresets==newPresets&&oldTemplates==newTemplates)return;
    _record(id,_BoardPatch(pa,pb,oldPresets==newPresets?null:oldPresets,oldPresets==newPresets?null:newPresets,oldTemplates==newTemplates?null:oldTemplates,oldTemplates==newTemplates?null:newTemplates));
  }
  /// A cross-board edit can affect another board that has subsequently changed.
  /// Refuse stale inverse patches instead of silently destroying that work.
  bool step(String id,CreativeStore store,{required bool redo}){
    final from=(redo?_redo:_undo)[id];if(from==null||from.isEmpty)return false;
    final command=from.last;if(!command.apply(store,redo))return false;
    from.removeLast();(redo?_undo:_redo).putIfAbsent(id,()=>[]).add(command);return true;
  }
}
abstract class _BoardCommand {bool apply(CreativeStore store,bool forward);}
class _AppendInk implements _BoardCommand {
  _AppendInk(this.id,this.raw);final String id,raw;
  @override bool apply(CreativeStore store,bool forward){
    final b=store.board(id);if(b==null)return false;
    final card=CreativeCard.fromJson(jsonDecode(raw) as Map<String,dynamic>);
    final existing=b.card(card.id);
    if(forward){if(existing!=null)return false;b.cards.add(card);}
    else{if(existing==null||jsonEncode(existing.toJson())!=raw)return false;b.remove({card.id});}
    return true;
  }
}
class _BoardPatch implements _BoardCommand {
  _BoardPatch(this.before,this.after,this.oldPresets,this.newPresets,this.oldTemplates,this.newTemplates);
  final Map<String,String?> before,after;
  final String? oldPresets,newPresets,oldTemplates,newTemplates;
  @override bool apply(CreativeStore store,bool forward){
    final expected=forward?before:after,target=forward?after:before;
    final expectedPresets=forward?oldPresets:newPresets,expectedTemplates=forward?oldTemplates:newTemplates;
    if(expectedPresets!=null&&jsonEncode(store.presets)!=expectedPresets)return false;
    if(expectedTemplates!=null&&jsonEncode(store.templates)!=expectedTemplates)return false;
    for(final e in expected.entries){final b=store.board(e.key);if((b==null?null:jsonEncode(b.toJson()))!=e.value)return false;}
    for(final e in target.entries){
      final at=store.boards.indexWhere((b)=>b.id==e.key);
      if(e.value==null){if(at>=0)store.boards.removeAt(at);continue;}
      final b=CreativeBoardData.fromJson(jsonDecode(e.value!) as Map<String,dynamic>);
      if(at<0){store.boards.add(b);}else{store.boards[at]=b;}
    }
    final presets=forward?newPresets:oldPresets,templates=forward?newTemplates:oldTemplates;
    if(presets!=null){store.presets.clear();for(final e in (jsonDecode(presets) as Map<String,dynamic>).entries){store.presets[e.key]=Map<String,String>.from(e.value as Map);}}
    if(templates!=null){store.templates..clear()..addAll(Map<String,String>.from(jsonDecode(templates) as Map));}
    return true;
  }
}
