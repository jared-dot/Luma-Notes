import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:notes/model.dart';
import 'package:notes/sync.dart';

String? header(http.Request request,String name) => request.headers.entries.where((e)=>e.key.toLowerCase()==name.toLowerCase()).firstOrNull?.value;
http.Response metadata(http.Request request,String tag) => http.Response('<d:multistatus xmlns:d="DAV:"><d:response><d:href>${request.url.path}</d:href><d:propstat><d:prop><d:getetag>$tag</d:getetag></d:prop><d:status>HTTP/1.1 200 OK</d:status></d:propstat></d:response></d:multistatus>',207);
void main(){
  final config=CloudConfig('https://example.test/nextcloud','u','p');
  test('DAV validator is quoted, weak or malformed values are rejected',(){
    expect(Dav.strongEtag('abc'),'"abc"');
    expect(Dav.strongEtag('"abc"'),'"abc"');
    expect(Dav.strongEtag('W/"abc"'),isNull);
    expect(Dav.strongEtag('*'),isNull);
    expect(Dav.strongEtag(''),isNull);
  });
  test('HTTP 423 retries the same conditional PUT and verifies the stored revision',()async{
    final note=newNote(folder:'',handwritten:false);
    final old={...note,'rev':newId()};
    var writes=0;String? payload;
    final d=Dav(config,client:MockClient((r)async{
      if(r.method=='PUT'){
        expect(header(r,'If-Match'),'"old"');
        expect(header(r,'If-None-Match'),isNull);
        payload??=r.body;expect(r.body,payload);writes++;
        return http.Response('',writes==1?423:204);
      }
      if(r.method=='PROPFIND')return metadata(r,'new');
      expect(r.method,'GET');return http.Response(jsonEncode(note),200);
    }));
    try{expect(await d.put(note,RemoteRecord(old,'"old"')),isTrue);expect(writes,2);expect(d.uploadedTag,'"new"');}finally{d.close();}
  });
  test('persistent HTTP 423 retains local note and never attempts an unlock',()async{
    final note=newNote(folder:'',handwritten:false);var writes=0;
    final d=Dav(config,client:MockClient((r)async{
      expect(r.method,'PUT');expect(header(r,'If-None-Match'),'*');writes++;
      return http.Response('',423);
    }));
    try{await expectLater(d.put(note,null),throwsA(isA<CloudException>().having((e)=>e.message,'message',contains('HTTP 423'))));expect(writes,3);expect(d.uploadedTag,isNull);}finally{d.close();}
  });
  test('native DAV ETag is used even when GET returns proxy ETag',()async{
    final note=newNote(folder:'',handwritten:false);var calls=0;
    final d=Dav(config,client:MockClient((r)async{
      calls++;
      if(r.method=='PROPFIND'){expect(header(r,'Depth'),'0');return metadata(r,'original');}
      expect(r.method,'GET');expect(header(r,'If-Match'),'"original"');expect(header(r,'Accept-Encoding'),'identity');
      return http.Response(jsonEncode(note),200,headers:{'etag':'"original-gzip"'});
    }));
    try{final remote=await d.get(note['id'] as String);expect(remote!.etag,'"original"');expect(remote.data,note);expect(calls,3);}finally{d.close();}
  });
  test('truncated JSON is retried without overwriting a remote note',()async{
    final note=newNote(folder:'',handwritten:false);var gets=0;
    final d=Dav(config,client:MockClient((r)async{
      if(r.method=='PROPFIND')return metadata(r,'original');
      expect(r.method,'GET');gets++;
      return http.Response(gets==1?'{"x":47.':jsonEncode(note),200);
    }));
    try{expect((await d.get(note['id'] as String))!.data,note);expect(gets,2);}finally{d.close();}
  });
  test('repeated invalid JSON reports the exact cloud revision, without writing',()async{
    final note=newNote(folder:'',handwritten:false);var gets=0;
    final d=Dav(config,client:MockClient((r)async{
      if(r.method=='PROPFIND')return metadata(r,'original');
      expect(r.method,'GET');gets++;return http.Response('{"x":47.',200);
    }));
    try{await expectLater(d.get(note['id'] as String),throwsA(isA<UnreadableRemote>().having((e)=>e.etag,'etag','"original"')));expect(gets,2);}finally{d.close();}
  });
  for(final code in [409,412]){
    test('HTTP $code with absent file reports rejection, not a cloud edit',()async{
      final note=newNote(folder:'',handwritten:false);var writes=0;
      final d=Dav(config,client:MockClient((r)async{
        if(r.method=='PUT'){writes++;expect(header(r,'If-None-Match'),'*');return http.Response('',code);}
        expect(r.method,'PROPFIND');return http.Response('',404);
      }));
      try{await expectLater(d.put(note,null),throwsA(isA<CloudException>().having((e)=>e.message,'message',contains('HTTP $code'))));expect(writes,1);}finally{d.close();}
    });
  }
  test('rejected write that is already stored can be marked synced',()async{
    final note=newNote(folder:'',handwritten:false);
    final d=Dav(config,client:MockClient((r)async{
      if(r.method=='PUT') return http.Response('',412);
      if(r.method=='PROPFIND')return metadata(r,'new');
      return http.Response(jsonEncode(note),200);
    }));
    try{expect(await d.put(note,null),isTrue);}finally{d.close();}
  });
  test('rejected create with a different remote note signals revision change',()async{
    final note=newNote(folder:'',handwritten:false);
    final other={...note,'rev':newId(),'title':'Different cloud content'};
    final d=Dav(config,client:MockClient((r)async{
      if(r.method=='PUT')return http.Response('',412);
      if(r.method=='PROPFIND')return metadata(r,'other');
      return http.Response(jsonEncode(other),200);
    }));
    try{expect(await d.put(note,null),isFalse);}finally{d.close();}
  });
  test('successful PUT without matching readback does not mark synced',()async{
    final note=newNote(folder:'',handwritten:false);
    final d=Dav(config,client:MockClient((r)async{
      if(r.method=='PUT')return http.Response('',201);
      return http.Response('',404);
    }));
    try{await expectLater(d.put(note,null),throwsA(isA<CloudException>()));}finally{d.close();}
  });
  test('changing remote validator during read retries against a fresh snapshot',()async{
    final note=newNote(folder:'',handwritten:false);var reads=0;
    final d=Dav(config,client:MockClient((r)async{
      if(r.method=='PROPFIND')return metadata(r,++reads==1?'before':'after');
      return http.Response(jsonEncode(note),200);
    }));
    try{final remote=await d.get(note['id'] as String);expect(remote!.etag,'"after"');expect(reads,4);}finally{d.close();}
  });
}
