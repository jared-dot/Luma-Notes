#!/usr/bin/env python3
"""Luna Notes source-release safety checks, standalone Python 3.

Run `python3 tools/preflight.py` before packaging Notes-source.zip.
The GitHub workflow's flutter analyze and flutter test remain authoritative.
"""
from pathlib import Path
import re
import sys

root=Path(__file__).resolve().parents[1]
issues=[]
for p in sorted((root/'lib').rglob('*.dart')):
    s=p.read_text(encoding='utf-8')
    # Regression: Dart lexes `flag?.9` as null-aware property access, NOT a ternary.
    if re.search(r'\?\.\d',s): issues.append(f'{p.relative_to(root)}: malformed fractional ternary (? .9)')
    # Regression: Flutter material icons use keyboard_arrow_up/down, not chevron_up/down.
    for icon in ('chevron_up','chevron_down'):
        if f'Icons.{icon}' in s: issues.append(f'{p.relative_to(root)}: unsupported Icons.{icon}')
pen=(root/'lib/shared_pen_toolbar.dart').read_text(encoding='utf-8')
# Keep the modern five-tool 3D selector intact. Each pen button must be a
# sibling of the color/minimize controls (not swallow the next widget).
# Content-sized tray retains the original compact pen geometry and utility group.
if 'painter:_PenTipPainter(' not in pen or 'preferredPenWidth' not in pen or 'maxWidth*.49' not in pen or 'widget.utilityBuilder!' not in pen:
    issues.append('lib/shared_pen_toolbar.dart: responsive 3D pen selector missing')
if "['pen','fountain','pencil','highlighter','eraser']" not in pen or 'wheelButton()' not in pen:
    issues.append('lib/shared_pen_toolbar.dart: one or more 3D tools missing')
pub=(root/'pubspec.yaml').read_text(encoding='utf-8')
version=re.search(r'^version:\s*(\d+\.\d+\.\d+)\+(\d+)\s*$',pub,re.M)
if version is None:
    issues.append('pubspec.yaml: cannot read application version')
else:
    app_version,build_number=version.groups()
    main=(root/'lib/main.dart').read_text(encoding='utf-8')
    tests=(root/'test/about_test.dart').read_text(encoding='utf-8')
    if f"static const version = '{app_version}';" not in main: issues.append('lib/main.dart: About version mismatch')
    if f"static const buildNumber = '{build_number}';" not in main: issues.append('lib/main.dart: About build number mismatch')
    if f'Version {app_version} (build {build_number})' not in tests: issues.append('test/about_test.dart: About version expectation mismatch')
# Android does not know a MIME type for .luna; validate the package after picking.
importer=main.split('Future<void> importLuna()',1)[-1].split('Future<void> logs()',1)[0]
if 'type: FileType.any' not in importer or 'allowedExtensions' in importer or 'LunaNativePackage.decodeRecovery' not in importer:
    issues.append('lib/main.dart: native document import must use an unrestricted picker and validate the package')
# v1.0.7 input regression guards. Keep the controls protected from native ink.
editor=(root/'lib/editor.dart').read_text(encoding='utf-8')
native=(root/'lib/native_ink.dart').read_text(encoding='utf-8')
board=(root/'lib/board.dart').read_text(encoding='utf-8')
if 'class NativeInkUiShield' not in native or '_NativeInkUiShields.globalRects' not in native:
    issues.append('lib/native_ink.dart: stylus UI shield missing')
if editor.count('NativeInkUiShield(child:')<3:
    issues.append('lib/editor.dart: incomplete stylus protection around editor controls')
if 'fingerDrawingEnabled' not in editor or "value:'fingerDrawing'" not in editor:
    issues.append('lib/editor.dart: finger-drawing toggle missing')
if "value:'fingerDrawing'" not in board or "preferences['fingerDrawing']==true" not in board:
    issues.append('lib/board.dart: finger-drawing toggle missing')
if "if((!wide&&!mobileSidebar)||filter.startsWith('board:'))headerAction(" not in main:
    issues.append('lib/main.dart: expanded tablet duplicate sidebar toggle not guarded')
# v1.0.7+13 large-board performance and full-bleed visual regression guards.
if 'const Positioned(bottom:0,left:0,right:0,child:LunaGlassEdge(height:150,bottom:true))' in editor:
    issues.append('lib/editor.dart: bottom editor fade should be removed')
layout_source=(root/'lib/responsive_layout.dart').read_text(encoding='utf-8')
if 'bool get separateEditorHeader => kind == LunaLayout.desktop;' not in layout_source:
    issues.append('lib/responsive_layout.dart: touch layouts must use the mobile floating header')
if 'if(!separate)Positioned(top:0,left:0,right:0,child:LunaGlassEdge(height:150,tint:editorWorkspaceColor))' not in editor:
    issues.append('lib/editor.dart: full-height mobile workspace-tinted top fade missing')
if 'if(!separate)Positioned(top:0,left:0,right:0,child:LunaGlassEdge(height:155))' not in board:
    issues.append('lib/board.dart: full-height mobile top-only gradient missing')
if 'Widget workspace(CreativeBoardData b)' not in board or "Positioned.fill(key:const ValueKey('board-content-viewport'),top:separate?safe.top+(topTools?112:56):0,child:shotsView?Padding(" not in board:
    issues.append('lib/board.dart: responsive canvas header reservation missing')
if 'canvas.drawPoints(ui.PointMode.points,dots' not in board:
    issues.append('lib/board.dart: batched grid dot renderer missing')
if 'paintRetainedInk(canvas,c,r,tier:tier,dpr:dpr)' not in board or 'detailScale:zoom' not in board:
    issues.append('lib/board.dart: retained vector stroke rendering missing')
if 'nativeRasterInk(' in board or 'nativeRasterInk(' in editor:
    issues.append('editor ink must not switch to explicit bitmap caches')
if 'ListView.builder(itemCount:shots.length+1' not in board:
    issues.append('lib/board.dart: lazy shot list missing')
model=(root/'lib/creative_board_model.dart').read_text(encoding='utf-8')
if 'final byId=<String,CreativeCard>{for(final card in cards)card.id:card};' not in model:
    issues.append('lib/creative_board_model.dart: indexed board visibility missing')
# One phone-style bottom editing tray on tablet and phone; Scroll/View leaves
# navigation available and makes the entire editing tray disappear.
if "if(!desktopText&&mode!='scroll'&&(mode!='ink'||selectedInk.isNotEmpty))Positioned(bottom:" not in editor or "if(mode=='ink'&&selectedInk.isEmpty)Positioned(" not in editor:
    issues.append('lib/editor.dart: Scroll/View editor-hide condition missing')
if 'if(wide)Positioned(top:safe.top+58' in editor:
    issues.append('lib/editor.dart: tablet still has a second top editing toolbar')
if "if(!shotsView&&tool!='Pan'&&!showPens)Positioned(bottom:" not in board or "if(!shotsView&&showPens)Positioned(" not in board:
    issues.append('lib/board.dart: Scroll/View board-hide condition missing')
if 'if(!shotsView&&wide)Positioned(top:' in board:
    issues.append('lib/board.dart: tablet still has a second top editing toolbar')
if 'HighlighterInkPainter(' not in editor or 'displayInk(raw).$1' not in editor or 'displayInk(raw).$2' not in editor:
    issues.append('lib/editor.dart: missing background highlight/foreground filter')
if "c.fields['tool']=='highlighter'" not in board or "'tool':selectedBoardPen" not in board:
    issues.append('lib/board.dart: board highlighter rendering metadata missing')
if 'pencilGrains=' not in editor or 'final chunks=<ui.Picture>[];' not in editor:
    issues.append('lib/editor.dart: dense-pencil/stroke performance paths missing')
if '_BoardLiveInkCache' not in board:
    issues.append('lib/board.dart: long live-stroke cache missing')
# v1.0.7+15 stylus/large-note guards (not a replacement for Flutter tests)
if 'pinchStartZoom' not in editor or 'topPageGutter(' not in editor:
    issues.append('lib/editor.dart: stable pinch and top header safe area missing')
if 'scheduleHeldShape()' not in editor or 'shapePreviewActive' not in editor:
    issues.append('lib/editor.dart: hold-to-shape preview path missing')
if 'ReorderableListView.builder' not in editor or 'Insert before' not in editor or 'Undo delete page' not in editor:
    issues.append('lib/editor.dart: modern page manager missing')
if 'heldAtEnd' not in native or 'heldAtEnd' not in (root/'tool/native/NativeInkBridge.kt').read_text(encoding='utf-8'):
    issues.append('native wet-ink held-shape commit bridge missing')
if 'pencilGrains=' not in editor:
    issues.append('lib/editor.dart: batched pencil grain missing')

# Both editors retain highlighter geometry without explicit ink bitmaps.
for name,source in [('Notes',editor),('Creative Board',board)]:
    if 'RetainedInkPathCache()' not in source:
        issues.append(f'{name}: retained highlighter path cache missing')
    if 'void compact(){' in source or 'stablePrefix' in source:
        issues.append(f'{name}: recursive live picture compaction reintroduced')
if issues:
    print('Luna Notes preflight FAILED:')
    for s in issues: print(' -',s)
    sys.exit(1)
print(f'Luna Notes {app_version}+{build_number} source preflight PASSED.')
print('Flutter analyze, tests, and on-device S Pen verification are still required.')

