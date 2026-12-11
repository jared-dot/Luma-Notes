import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:notes/cloud_login.dart';
import 'package:notes/editor.dart';
import 'package:notes/model.dart';

void main(){
  test('authorization polling retains its token through connection errors and 503',()async{
    var calls=0;final statuses=<String>[];
    final flow=BrowserLogin(client:MockClient((r)async{
      calls++;
      if(calls==1)return http.Response('{"poll":{"endpoint":"https://example.test/login/v2/poll","token":"test"},"login":"https://example.test/login/v2/flow/test"}',200);
      expect(r.bodyFields['token'],'test');
      if(calls==2)throw http.ClientException('Failed host lookup: private.example');
      if(calls==3)return http.Response('',503);
      if(calls==4)return http.Response('',404);
      return http.Response('{"server":"https://example.test","loginName":"u","appPassword":"secret"}',200);
    }));
    try{final c=await flow.run('https://example.test',onBrowser:(_){},openBrowser:(_)async=>true,onStatus:statuses.add,pollInterval:Duration.zero);expect(c.user,'u');expect(c.password,'secret');expect(calls,5);expect(statuses.any((s)=>s.contains('DNS')),true);expect(statuses.any((s)=>s.contains('503')),true);expect(statuses.join(),isNot(contains('private.example')));}finally{flow.cancel();}
  });
  test('audio uses independent content addressed blobs and survives moving/reload',()async{
    final dir=Directory.systemTemp.createTempSync('luna-audio');
    try{final v=Vault(File('${dir.path}/vault.json'));final note=newNote(folder:'',handwritten:false);final p=note['pages'][0] as Map;final data=base64Encode([11,21,31,41]);p['audio']=[{'id':newId(),'name':'recording.m4a','data':data,'h':100.0}];v.save(note);final id=note['id'] as String;final first=jsonDecode(File('${v.recordDir.path}/$id.json').readAsStringSync());final hash=first['pages'][0]['audio'][0]['data']['blob'];expect(hash,hasLength(64));final moved=copyJson(v.records[id]!);moved['pages'][0]['audio'][0]['angle']=.4;v.save(moved);final second=jsonDecode(File('${v.recordDir.path}/$id.json').readAsStringSync());expect(second['pages'][0]['audio'][0]['data']['blob'],hash);expect(v.blobDir.listSync(),hasLength(1));final reopened=Vault(v.file)..load();expect(reopened.records[id]!['pages'][0]['audio'][0]['data'],data);expect(reopened.records[id]!['pages'][0]['audio'][0]['angle'],.4);await Future<void>.delayed(Duration.zero);}finally{dir.deleteSync(recursive:true);}
  });
  test('smooth path preserves both endpoints; raw mode retains corners',(){
    const points=[Offset(0,0),Offset(10,10),Offset(20,0)];final smooth=smoothInkPath(points,.65).computeMetrics().single;final raw=smoothInkPath(points,0).computeMetrics().single;expect(smooth.length,lessThan(raw.length));expect(smooth.getTangentForOffset(0)!.position,points.first);final end=smooth.getTangentForOffset(smooth.length)!.position;expect(end.dx,closeTo(20,.01));expect(end.dy,closeTo(0,.01));
  });
  test('live cache extends completed chunks as more real points arrive',(){
    final cache=LiveInkCache();final pts=<List<double>>[for(int i=0;i<70;i++)[i/300,20.0+i/3,.5]];final stroke={'tool':'pen','color':0xff000000,'width':2.5,'pressureWidth':true,'points':pts};
    void paint(){final recorder=ui.PictureRecorder();cache.paint(Canvas(recorder),const Size(300,400),stroke,false);recorder.endRecording().dispose();}
    try{paint();final chunks=cache.chunks.length;expect(chunks,greaterThan(0));pts.addAll([for(int i=70;i<110;i++)[i/300,20.0+i/3,.5]]);paint();expect(cache.chunks.length,greaterThan(chunks));expect(pts.length,110);}finally{cache.clear();}
  });
  test('copying JSON retains attachment strings but isolates mutable nested data',(){
    final source=<String,dynamic>{'pages':[{'audio':[{'data':base64Encode([1,2,3])}]}]};final copied=copyJson(source);expect(jsonValuesEqual(source,copied),true);copied['pages'][0]['audio'][0]['name']='changed';expect(jsonValuesEqual(source,copied),false);expect(source['pages'][0]['audio'][0]['name'],isNull);expect(identical(source['pages'][0]['audio'][0]['data'],copied['pages'][0]['audio'][0]['data']),true);
  });
}
