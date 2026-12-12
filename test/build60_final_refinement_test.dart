import 'dart:io';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notes/library_visibility.dart';
import 'package:notes/main.dart';
import 'package:notes/model.dart';
import 'package:notes/png_export.dart';
import 'package:notes/responsive_layout.dart';

void main(){
  test('nested remote boards are never independent Home items and survive reload',(){
    final dir=Directory.systemTemp.createTempSync('notes60-hierarchy');
    final file=File('${dir.path}/vault.json');
    final v=Vault(file);
    Vault? reopened;
    try{
      final parent=newBoard()..['title']='Parent';
      final parentId=parent['id'] as String;
      final child=newBoard()..['title']='Equipment'..['parentBoard']=parentId;
      final childId=child['id'] as String;
      v.save(parent);v.acceptRemote(childId,child,etag:'"remote"');
      v.setPreference('pin-$childId',true);v.markOpened(childId);
      expect(libraryRootDocument(v.records[parentId]!,v.records),isTrue);
      expect(libraryRootDocument(v.records[childId]!,v.records),isFalse);
      expect(homeLibrarySections(v.records.values.toList(),v).expand((s)=>s.$2).map((r)=>r['id']),[parentId]);
      reopened=Vault(file)..load();
      expect(reopened.records[childId]!['parentBoard'],parentId);
      expect(reopened.records[childId]!['rev'],child['rev']);
      expect(reopened.boardTree(parentId),{parentId,childId});
      expect(libraryRootDocument(reopened.records[childId]!,reopened.records),isFalse);
      expect(libraryRootDocument(child,{}),isTrue); // recover an orphan; do not mutate it.
    }finally{reopened?.dispose();v.dispose();dir.deleteSync(recursive:true);}
  });
  test('live Vault coalesces notifications and discards a queued notification on disposal',() async {
    final dir=Directory.systemTemp.createTempSync('notes60-notifications');
    final v=Vault(File('${dir.path}/vault.json'));
    var disposed=false;
    try{
      var notifications=0;
      v.addListener(()=>notifications++);
      v.save(newBoard());
      v.setPreference('example',true);
      expect(notifications,0);
      await Future<void>.delayed(Duration.zero);
      expect(notifications,1);
      v.setPreference('example',false);
      v.dispose();disposed=true;
      await Future<void>.delayed(Duration.zero);
      expect(notifications,1);
      final reopened=Vault(v.file)..load();
      try{expect(reopened.preferences['example'],false);}finally{reopened.dispose();}
    }finally{
      if(!disposed)v.dispose();
      dir.deleteSync(recursive:true);
    }
  });
  testWidgets('disposing Vault cancels pending idle view writes',(tester) async {
    final dir=Directory.systemTemp.createTempSync('notes60-view-dispose');
    final v=Vault(File('${dir.path}/vault.json'));
    var disposed=false;
    try{
      final note=newNote(folder:'',handwritten:false);
      v.save(note);
      await tester.pump();
      final before=v.file.readAsStringSync();
      v.inkInProgress=true;
      v.rememberView(note['id'] as String,1,2);
      await tester.pump(const Duration(milliseconds:600));
      v.dispose();disposed=true;
      v.inkInProgress=false;
      await tester.pump(const Duration(seconds:2));
      expect(v.file.readAsStringSync(),before);
    }finally{
      if(!disposed)v.dispose();
      dir.deleteSync(recursive:true);
    }
  });
  test('mobile floating header is retained on phones and both tablet orientations, not Windows',(){
    expect(LunaLayoutSpec.resolve(const Size(390,840),TargetPlatform.android).separateEditorHeader,isFalse);
    expect(LunaLayoutSpec.resolve(const Size(840,390),TargetPlatform.android).separateEditorHeader,isFalse);
    expect(LunaLayoutSpec.resolve(const Size(800,1200),TargetPlatform.android).separateEditorHeader,isFalse);
    expect(LunaLayoutSpec.resolve(const Size(1200,800),TargetPlatform.android).separateEditorHeader,isFalse);
    expect(LunaLayoutSpec.resolve(const Size(580,800),TargetPlatform.android).separateEditorHeader,isFalse);
    expect(LunaLayoutSpec.resolve(const Size(500,900),TargetPlatform.windows).separateEditorHeader,isTrue);
  });
  test('PNG page archive retains byte contents, title and numerical ordering',(){
    final a=Uint8List.fromList([137,80,78,71,1]);
    final b=Uint8List.fromList([137,80,78,71,2]);
    final first=pngExportPageName('Project: A',1,12),last=pngExportPageName('Project: A',12,12);
    expect(first,'Project_ A-page-001.png');expect(last,'Project_ A-page-012.png');
    final decoded=ZipDecoder().decodeBytes(encodePngPages({first:a,last:b}));
    expect(decoded.files.map((f)=>f.name),[first,last]);
    expect(decoded.files.first.content,a);expect(decoded.files.last.content,b);
  });
  test('PNG render budget preserves Long page resolution or rejects the request',(){
    expect(pngExportRatio(400,518),1.5);
    expect(pngExportRatio(400,6000),1.5);
    expect(()=>pngExportRatio(400,16000),throwsFormatException);
    expect(()=>pngExportRatio(double.nan,518),throwsFormatException);
  });
}
