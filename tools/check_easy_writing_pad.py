#!/usr/bin/env python3
"""Static integration smoke checks, not a Dart compiler or runtime test."""
from pathlib import Path
root=Path(__file__).resolve().parents[1]
e=(root/'lib/editor.dart').read_text();p=(root/'lib/easy_writing_pad.dart').read_text();s=(root/'lib/spatial_editor.dart').read_text();t=(root/'test/easy_writing_pad_test.dart').read_text()
checks={
 'live clipped page underlay': all(x in e for x in ['underlay:ClipRect','sharedController:session(owner).controller','precisionAttachment:','precisionRegion:source','PdfPageRaster(','SpatialPageEditor(']) and 'captureEasySnapshot(' not in e and 'captureEasyDetailSnapshot(' not in e,
 'locked overview and independent precision scale': all(x in e for x in ['padPanelRect.width/math.max(1.0,padTargetSize.width)',"fitLabel:padOpen&&padOrientation==Orientation.landscape?'65% overview':'Fit to width'",'scale:pageRenderScale(b.maxWidth)','fixedScale:padOpen','sharedPreviewScene:','RenderLod.fitWidthScale(padOpen?padPageZoom:zoom']) and 'fitPage()' not in e and 'padOpen ? .24' not in e,
 'shared ink renderer and clipped attachments': 'CompletedInkLayer(' in e and 'paintRegion' in s and 'region:widget.precisionRegion' in e,
 'bounded surface and triangular grips': all(x in p for x in ['2000000','EasyResizeGrip','_EasyTriangle','NativeInkRegion']) and 'Resize writing selection' in e,
 'coordinate mapping and history': 'easyWritingMapStroke(' in e and 'recordInkAppend(' in e,
 'orientation-aware overview': 'easyWritingLandscapeFraction = .65' in p and 'Orientation.landscape ? easyWritingLandscapeFraction : 1.0' in p and 'easyWritingOverviewZoom(fitWidthZoom,orientation:padOrientation)' in e and 'MediaQuery.orientationOf(ctx)' in e and 'padPrecisionBase' in e,
 'regression tests present': 'fixed four-times fit-width' in t and 'physical pixel budget' in t,
 'version synchronized': 'version: 1.0.9+65' in (root/'pubspec.yaml').read_text() and "buildNumber = '65'" in (root/'lib/main.dart').read_text(),
}
for label,ok in checks.items(): print(('PASS' if ok else 'FAIL')+' '+label)
if not all(checks.values()): raise SystemExit(1)
print('Static audit passed; Flutter compilation and device QA remain pending.')
