import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notes/editor.dart';
import 'package:notes/model.dart';
import 'package:notes/page_flow.dart';
import 'package:notes/shared_pen_toolbar.dart';

void main(){
  test('dark pen preview has contrast without changing the actual selected ink',(){
    const ink=Colors.black, surface=Color(0xff252528);
    final display=penPreviewColor(ink,surface);
    expect(display, isNot(ink));
    expect(display, isNot(Colors.white));
    expect(penPreviewColor(const Color(0xff303030),surface).computeLuminance(),greaterThan(display.computeLuminance()));
    expect(penUiContrast(display,surface),greaterThanOrEqualTo(2.2));
    expect(penPreviewColor(Colors.red,Colors.white),Colors.red);
    expect(penPreviewColor(Colors.white,surface),Colors.white);
  });
  test('lasso follows logical displacement and clamps once to page edges',(){
    const bounds=Rect.fromLTWH(20,30,50,60), page=Size(200,300);
    expect(boundedInkDrag(bounds,const Offset(12,-10),page),const Offset(12,-10));
    expect(boundedInkDrag(bounds,const Offset(300,-100),page),const Offset(130,-30));
  });
  test('prepared open retains independent original and initial undo snapshots',(){
    final original=newNote(folder:'',handwritten:true);
    final prepared=prepareNoteOpening(original);
    final editable=prepared['note'] as Json;
    final pages=editable['pages'] as List;
    final history=DocumentTimeline.fromSnapshot(prepared['history'] as List,0);
    (pages.first['ink'] as List).add({'points':[[.1,12,1]]});
    history.recordInkAppend(pages,0);
    expect(original['pages'].first['ink'],isEmpty);
    expect(history.step(redo:false)!.$1.first['ink'],isEmpty);
    expect(history.step(redo:true)!.$1.first['ink'],hasLength(1));
  });
  test('PDF inversion transforms RGB and leaves alpha unchanged',(){
    List<double> transform(List<double> rgba)=>List.generate(4,(i){final base=i*5;return pdfDarkMatrix[base]*rgba[0]+pdfDarkMatrix[base+1]*rgba[1]+pdfDarkMatrix[base+2]*rgba[2]+pdfDarkMatrix[base+3]*rgba[3]+pdfDarkMatrix[base+4];});
    expect(transform([255,255,255,255]),[0,0,0,255]);
    expect(transform([0,0,0,128]),[255,255,255,128]);
  });
  test('Home open frequency survives local reload and does not change note revision',(){
    final dir=Directory.systemTemp.createTempSync('notes-home45');
    try{final file=File('${dir.path}/vault.json'),vault=Vault(file);
      final note=newNote(folder:'',handwritten:false),id=note['id'] as String;
      vault.save(note);final rev=vault.records[id]!['rev'];vault.markOpened(id);vault.markOpened(id);
      final reload=Vault(file)..load();expect(reload.openCount(reload.records[id]!),2);expect(reload.records[id]!['rev'],rev);
    }finally{dir.deleteSync(recursive:true);}
  });
}
