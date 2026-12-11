import 'package:flutter_test/flutter_test.dart';
import 'package:notes/model.dart';

void main(){
  test('new notes persist a device-independent logical page width',(){
    final a=newNote(folder:'',handwritten:true);
    final b=newNote(folder:'',handwritten:false);
    expect(a['pages'][0]['paperWidth'],defaultDocumentPaperWidth);
    expect(b['pages'][0]['paperWidth'],defaultDocumentPaperWidth);
    expect(ensureDocumentPaperWidths(a),isFalse);
  });
  test('legacy width normalization preserves known widths and all stroke/object coordinates',(){
    final ink=[{'points':[[.25,120.0,1.0]],'width':2.5}];
    final images=[{'freeX':50.0,'freeY':100.0,'w':.5,'h':100.0}];
    final a={...newPage(paperWidth:680), 'ink':ink,'images':images};
    final b=newPage();
    final c=newPage(paperWidth:360);
    final note=newNote(folder:'',handwritten:true)..['pages']=[a,b,c];
    final beforeInk=copyJsonValue(ink), beforeImages=copyJsonValue(images);
    expect(ensureDocumentPaperWidths(note),isTrue);
    expect(a['paperWidth'],680);
    expect(b['paperWidth'],680);
    expect(c['paperWidth'],360);
    expect(a['ink'],beforeInk);
    expect(a['images'],beforeImages);
    expect(ensureDocumentPaperWidths(note),isFalse);
  });
  test('all-legacy document has a stable fallback, independent of device',(){
    final r=newNote(folder:'',handwritten:false)..['pages']=[newPage(),newPage()];
    expect(ensureDocumentPaperWidths(r),isTrue);
    expect((r['pages'] as List).every((p)=>p['paperWidth']==defaultDocumentPaperWidth),isTrue);
  });
  test('blank note cleanup never includes names, drawings, objects or list markers',(){
    final r=newNote(folder:'',handwritten:false);
    expect(isEmptyUntitledNote(r),isTrue);
    r['pages'].add(newPage());
    expect(isEmptyUntitledNote(r),isTrue);
    r['title']='Keep this';expect(isEmptyUntitledNote(r),isFalse);r['title']='';
    final page=r['pages'][0] as Map;
    for(final kind in ['ink','images','tables','audio']){
      page[kind]=[{}];expect(isEmptyUntitledNote(r),isFalse);page[kind]=[];
    }
    page['pdfBackground']='pdf';expect(isEmptyUntitledNote(r),isFalse);page.remove('pdfBackground');
    for(final kind in ['ordered','bullet','unchecked','checked']){
      page['delta']=[{'insert':'\n','attributes':{'list':kind}}];expect(isEmptyUntitledNote(r),isFalse);
    }
    page['delta']=[{'insert':{'custom':'object'}},{'insert':'\n'}];expect(isEmptyUntitledNote(r),isFalse);
    page['delta']=[{'insert':'Some text\n'}];expect(isEmptyUntitledNote(r),isFalse);
    page['delta']=[{'insert':'\n'}];expect(isEmptyUntitledNote(r),isTrue);
    r['trash']=true;expect(isEmptyUntitledNote(r),isFalse);
  });
}
