import 'dart:collection';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui';
import 'model.dart' show newId;

/// Independent local board format. IDs are stable across moves and connectors.
class CreativeCard {
  CreativeCard(this.id, String kind, String title, Rect rect, {String body = '',
    String? parent, String? target, String? asset, int color = 0xffe5dcfb,
    bool collapsed = false, bool done = false, double angle = 0, bool followAccent=false,
    Map<String, String>? fields, List<Offset>? points})
    : _kind=kind, _title=title, _rect=rect, _body=body, _parent=parent, _target=target, _asset=asset, _color=color, _collapsed=collapsed, _done=done, _angle=angle, _followAccent=followAccent,
      points = List<Offset>.unmodifiable(points ?? const <Offset>[]) {
    this.fields = _CardFields(fields, _changed);
  }
  final String id;
  late final Map<String,String> fields;
  final List<Offset> points;
  Object _renderIdentity = Object();
  Object get renderIdentity => _renderIdentity;
  BoardRenderRevision? renderOwner;
  void _changed() {
    _renderIdentity = Object();
    renderOwner?.invalidate();
  }
  int resolvedColor(int accent)=>followAccent?accent:color;
  String _kind;
  String get kind => _kind;
  set kind(String value) { if (_kind != value) { _kind = value; _changed(); } }
  String _title;
  String get title => _title;
  set title(String value) { if (_title != value) { _title = value; _changed(); } }
  Rect _rect;
  Rect get rect => _rect;
  set rect(Rect value) { if (_rect != value) { _rect = value; _changed(); } }
  String _body;
  String get body => _body;
  set body(String value) { if (_body != value) { _body = value; _changed(); } }
  String? _parent;
  String? get parent => _parent;
  set parent(String? value) { if (_parent != value) { _parent = value; _changed(); } }
  String? _target;
  String? get target => _target;
  set target(String? value) { if (_target != value) { _target = value; _changed(); } }
  String? _asset;
  String? get asset => _asset;
  set asset(String? value) { if (_asset != value) { _asset = value; _changed(); } }
  int _color;
  int get color => _color;
  set color(int value) { if (_color != value) { _color = value; _changed(); } }
  bool _collapsed;
  bool get collapsed => _collapsed;
  set collapsed(bool value) { if (_collapsed != value) { _collapsed = value; _changed(); } }
  bool _done;
  bool get done => _done;
  set done(bool value) { if (_done != value) { _done = value; _changed(); } }
  double _angle;
  double get angle => _angle;
  set angle(double value) { if (_angle != value) { _angle = value; _changed(); } }
  bool _followAccent;
  bool get followAccent => _followAccent;
  set followAccent(bool value) { if (_followAccent != value) { _followAccent = value; _changed(); } }
  late final int pointSignature=Object.hashAll(points);
  bool get container => kind == 'Group' || kind == 'Column';
  Map<String,dynamic> toJson() => {'id':id,'kind':kind,'title':title,'body':body,
    'rect':[rect.left,rect.top,rect.width,rect.height], 'parent':parent,
    'target':target,'asset':asset,'color':color,'followAccent':followAccent,'collapsed':collapsed,'done':done,
    'angle':angle,'fields':fields,'points':[for(final p in points)[p.dx,p.dy]]};
  factory CreativeCard.fromJson(Map<String,dynamic> m) {
    final r=(m['rect'] as List).cast<num>();
    return CreativeCard(m['id'] as String,m['kind'] as String,m['title'] as String,
      Rect.fromLTWH(r[0].toDouble(),r[1].toDouble(),r[2].toDouble(),r[3].toDouble()),
      body:m['body'] as String? ?? '',parent:m['parent'] as String?,target:m['target'] as String?,asset:m['asset'] as String?,
      color:m['color'] as int? ?? 0xffe5dcfb,followAccent:m['followAccent']==true,collapsed:m['collapsed']==true,done:m['done']==true,
      angle:(m['angle'] as num? ?? 0).toDouble(),fields:Map<String,String>.from(m['fields'] as Map? ?? {}),
      points:[for(final p in m['points'] as List? ?? []) Offset((p[0] as num).toDouble(),(p[1] as num).toDouble())]);
  }
}
// The index attaches visible cards to this board's rendering generation.
class BoardRenderRevision {
  int value = 0;
  void invalidate() { value++; }
}

class _CardFields extends MapBase<String,String> {
  _CardFields(Map<String,String>? source, this.changed)
      : valuesByKey = Map.of(source ?? const {});
  final Map<String,String> valuesByKey;
  final void Function() changed;
  @override String? operator [](Object? key) => valuesByKey[key];
  @override void operator []=(String key, String value) {
    if (valuesByKey[key] == value) return;
    valuesByKey[key] = value;
    changed();
  }
  @override Iterable<String> get keys => valuesByKey.keys;
  @override String? remove(Object? key) {
    final old = valuesByKey.remove(key);
    if (old != null) changed();
    return old;
  }
  @override void clear() {
    if (valuesByKey.isEmpty) return;
    valuesByKey.clear();
    changed();
  }
}
class CreativeBoardData {
  final renderRevision = BoardRenderRevision();
  CreativeBoardData(this.id,this.name,{this.parent,this.folder=false});
  final String id;
  String name;
  String? parent;
  final bool folder;
  final cards=<CreativeCard>[];
  final edges=<List<String>>[];
  Map<String,dynamic> toJson()=>{'id':id,'name':name,'parent':parent,'folder':folder,
    'cards':[for(final c in cards)c.toJson()],'edges':edges};
  factory CreativeBoardData.fromJson(Map<String,dynamic> m)=>CreativeBoardData(m['id'] as String,m['name'] as String,parent:m['parent'] as String?,folder:m['folder']==true)
    ..cards.addAll((m['cards'] as List? ?? []).map((x)=>CreativeCard.fromJson(Map<String,dynamic>.from(x as Map))))
    ..edges.addAll((m['edges'] as List? ?? []).map((x)=>List<String>.from(x as List)));
  CreativeCard? card(String id) {for(final c in cards){if(c.id==id)return c;}return null;}
  bool hidden(CreativeCard c) {
    final seen=<String>{c.id};var id=c.parent;
    while(id!=null&&seen.add(id)){final p=card(id);if(p==null)return false;if(p.collapsed)return true;id=p.parent;}
    return false;
  }
  // A single indexed visibility pass prevents O(n²) parent searches on large
  // boards. The index is intentionally local to each read: moves, grouping,
  // collapse, undo and imports are immediately reflected without stale caches.
  Iterable<CreativeCard> get visible sync* {
    if(cards.every((card)=>card.parent==null)){yield* cards;return;}
    final byId=<String,CreativeCard>{for(final card in cards)card.id:card};
    final memo=<String,bool>{};
    bool isHidden(CreativeCard item){
      if(item.parent==null)return false;
      final known=memo[item.id];if(known!=null)return known;
      final traversed=<CreativeCard>[];
      final seen=<String>{};
      var cursor=item;
      var result=false;
      while(seen.add(cursor.id)){
        final cached=memo[cursor.id];
        if(cached!=null){result=cached;break;}
        traversed.add(cursor);
        final parentId=cursor.parent;
        if(parentId==null)break;
        final parent=byId[parentId];
        if(parent==null)break;
        if(parent.collapsed){result=true;break;}
        cursor=parent;
      }
      for(final entry in traversed){memo[entry.id]=result;}
      return result;
    }
    for(final card in cards){if(!isHidden(card))yield card;}
  }
  Rect visualRect(CreativeCard c)=>c.collapsed&&c.container?Rect.fromLTWH(c.rect.left,c.rect.top,c.rect.width,42):c.rect;
  Set<String> expandedSelection(Set<String> ids) {
    final all={...ids};bool changed=true;
    while(changed){changed=false;for(final c in cards){if(all.contains(c.parent)&&all.add(c.id))changed=true;}}
    return all;
  }
  Rect bounds(Iterable<CreativeCard> items) {
    Rect? result;for(final c in items){final r=visualRect(c);result=result==null?r:result.expandToInclude(r);}return result??const Rect.fromLTWH(0,0,320,240);
  }
  void connect(String a,String b,{String? fromSide,String? toSide}){if(a!=b&&card(a)!=null&&card(b)!=null&&!edges.any((e)=>e[0]==a&&e[1]==b))edges.add([a,b,if(fromSide!=null)fromSide,if(toSide!=null)toSide]);}
  void remove(Set<String> ids){ // Removing a container unwraps its children, not deletes them.
    for(final c in cards){if(ids.contains(c.parent))c.parent=null;}
    cards.removeWhere((c)=>ids.contains(c.id));edges.removeWhere((e)=>e.any(ids.contains));
  }
  CreativeCard? visibleEndpoint(String id){var c=card(id);final seen=<String>{};while(c!=null&&hidden(c)&&seen.add(c.id)){c=c.parent==null?null:card(c.parent!);}return c;}
}
class CreativeStore {
  int serial=0;
  final boards=<CreativeBoardData>[];
  final presets=<String,Map<String,String>>{};
  final templates=<String,String>{};
  String id(){serial++;return newId();}
  CreativeBoardData? board(String id){for(final b in boards){if(b.id==id)return b;}return null;}
  CreativeBoardData create(String name,{String? parent,bool folder=false}){final b=CreativeBoardData(id(),name,parent:parent,folder:folder);boards.add(b);return b;}
  bool canMove(String id,String? parent){final seen=<String>{id};while(parent!=null){if(!seen.add(parent))return false;final b=board(parent);if(b==null)return false;parent=b.parent;}return true;}
  String encode()=>jsonEncode({'version':1,'serial':serial,'boards':[for(final b in boards)b.toJson()], 'presets':presets,'templates':templates});
  factory CreativeStore.decode(String text){final m=jsonDecode(text) as Map<String,dynamic>;if(m['version']!=1)throw const FormatException('Unsupported creative workspace format');
    final s=CreativeStore()..serial=m['serial'] as int;
    s.boards.addAll((m['boards'] as List).map((b)=>CreativeBoardData.fromJson(Map<String,dynamic>.from(b as Map))));
    for(final e in (m['presets'] as Map? ?? {}).entries){s.presets[e.key as String]=Map<String,String>.from(e.value as Map);}
    s.templates.addAll(Map<String,String>.from(m['templates'] as Map? ?? {}));return s;}
  CreativeStore();
  /// Clone linked descendants with new IDs and remap their internal references.
  String? cloneLinked(String? source,String parent,Set<String> visiting,{Map<String,CreativeBoardData> snapshots=const {}}){if(source==null||!visiting.add(source))return null;final src=snapshots[source]??board(source);if(src==null){visiting.remove(source);return null;}final dest=create(src.name,parent:parent,folder:src.folder);final ids={for(final c in src.cards)c.id:id()};for(final c in src.cards){final m=c.toJson();m['id']=ids[c.id];m['parent']=ids[c.parent];m['target']=cloneLinked(c.target,dest.id,visiting,snapshots:snapshots);dest.cards.add(CreativeCard.fromJson(m));}for(final e in src.edges){if(e.length>=2&&ids.containsKey(e[0])&&ids.containsKey(e[1]))dest.connect(ids[e[0]]!,ids[e[1]]!,fromSide:e.length>2?e[2]:null,toSide:e.length>3?e[3]:null);}visiting.remove(source);return dest.id;}
  String templateSnapshot(CreativeBoardData root){final found=<String,CreativeBoardData>{};void visit(CreativeBoardData b){if(found.containsKey(b.id))return;found[b.id]=b;for(final c in b.cards){if(c.target!=null){final child=board(c.target!);if(child!=null)visit(child);}}}visit(root);return jsonEncode({'root':root.id,'boards':[for(final b in found.values)b.toJson()]});}
  Iterable<CreativeBoardData> templateBoards(String snapshot)sync*{final raw=jsonDecode(snapshot) as Map<String,dynamic>;if(raw['boards'] is List){for(final b in raw['boards'] as List){yield CreativeBoardData.fromJson(Map<String,dynamic>.from(b as Map));}}else{yield CreativeBoardData.fromJson(raw);}}
  void applyTemplate(CreativeBoardData target,String snapshot){final raw=jsonDecode(snapshot) as Map<String,dynamic>;final snapshots={for(final b in templateBoards(snapshot))b.id:b};final src=raw['root'] is String?snapshots[raw['root']]!:snapshots.values.first;final ids={for(final c in src.cards)c.id:id()};
    final dx=target.cards.isEmpty?0.0:target.bounds(target.cards).right+48-src.bounds(src.cards).left;
    for(final c in src.cards){final m=c.toJson();m['id']=ids[c.id];m['parent']=ids[c.parent];final r=c.rect.shift(Offset(dx,0));m['rect']=[r.left,r.top,r.width,r.height];if(c.target!=null)m['target']=cloneLinked(c.target,target.id,{target.id,src.id},snapshots:snapshots);target.cards.add(CreativeCard.fromJson(m));}
    for(final e in src.edges){if(ids.containsKey(e[0])&&ids.containsKey(e[1]))target.connect(ids[e[0]]!,ids[e[1]]!,fromSide:e.length>2?e[2]:null,toSide:e.length>3?e[3]:null);}
  }
}
Offset creativeSnap(Offset p,double step)=>Offset((p.dx/step).round()*step,(p.dy/step).round()*step);
Offset creativeAnchor(Rect r,Offset towards){final d=towards-r.center;if(d.distanceSquared==0)return r.center;final scale=1/math.max(d.dx.abs()/math.max(1,r.width/2),d.dy.abs()/math.max(1,r.height/2));return r.center+d*scale;}
