import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:notes/cloud_login.dart';
import 'package:notes/sync.dart';

void main(){
  test('base URL keeps Nextcloud subfolder and separates login from DAV user ID',(){
    final c=CloudConfig(' example.test/nextcloud/ ',' login@example.test ',' password ',userId:'actual-id');
    expect(c.server,'https://example.test/nextcloud');
    expect(c.user,'login@example.test');
    expect(c.password,'password');
    expect(c.root.toString(),'https://example.test/nextcloud/remote.php/dav/files/actual-id/LunaNotes-v1/');
    expect(CloudConfig.fromJson(c.toJson()).account,c.account);
    expect(()=>CloudConfig('http://example.test','u','p'),throwsFormatException);
  });
  test('identify account via OCS before constructing the DAV directory',()async{
    final d=Dav(CloudConfig('https://example.test/nextcloud','email','test-token'),client:MockClient((r)async{
      expect(r.url.path,'/nextcloud/ocs/v2.php/cloud/user');
      expect(r.headers.entries.firstWhere((e)=>e.key.toLowerCase()=='ocs-apirequest').value,'true');
      expect(r.headers.entries.firstWhere((e)=>e.key.toLowerCase()=='authorization').value,'Basic ${base64Encode(utf8.encode('email:test-token'))}');
      return http.Response('{"ocs":{"data":{"id":"actual-id"}}}',200);
    }));
    try{final c=await d.identify();expect(c.userId,'actual-id');expect(c.user,'email');}finally{d.close();}
  });
  test('existing sync directory is read without an unnecessary MKCOL',()async{
    final d=Dav(CloudConfig('https://example.test','u','p'),client:MockClient((r)async{
      expect(r.method,'PROPFIND');return http.Response('',207);
    }));try{await d.ensureRoot();}finally{d.close();}
  });
  test('missing directory checks account home before creating folder',()async{
    final calls=<String>[];
    final d=Dav(CloudConfig('https://example.test/nextcloud','u','p'),client:MockClient((r)async{
      calls.add('${r.method} ${r.url.path}');return http.Response('',[404,207,201][calls.length-1]);
    }));try{await d.ensureRoot();expect(calls,[
      'PROPFIND /nextcloud/remote.php/dav/files/u/LunaNotes-v1/',
      'PROPFIND /nextcloud/remote.php/dav/files/u/',
      'MKCOL /nextcloud/remote.php/dav/files/u/LunaNotes-v1']);}finally{d.close();}
  });
  test('401 stops before any cloud mutation',()async{
    var calls=0;final d=Dav(CloudConfig('https://example.test','u','p'),client:MockClient((r)async{calls++;expect(r.method,'PROPFIND');return http.Response('',401);}));
    try{await expectLater(d.ensureRoot(),throwsA(isA<CloudException>()));expect(calls,1);}finally{d.close();}
  });
  test('browser login uses the server app password and rejects foreign origins',()async{
    var count=0;
    final b=BrowserLogin(client:MockClient((r)async{
      count++;expect(r.method,'POST');expect(r.headers.keys.any((k)=>k.toLowerCase()=='authorization'),false);
      if(count==1){expect(r.url.path,'/nextcloud/index.php/login/v2');return http.Response('{"poll":{"endpoint":"https://example.test/nextcloud/login/v2/poll","token":"token"},"login":"https://example.test/nextcloud/login/v2/flow/token"}',200);}
      expect(r.url.path,'/nextcloud/login/v2/poll');expect(r.bodyFields['token'],'token');
      if(count==2)return http.Response('',404);
      return http.Response('{"server":"https://example.test/nextcloud","loginName":"login","appPassword":"app-token"}',200);
    }));
    try{final c=await b.run('example.test/nextcloud',onBrowser:(_){},openBrowser:(u)async=>true);expect(c.user,'login');expect(c.password,'app-token');expect(count,3);
      expect(()=>BrowserLogin.sameOrigin(Uri.parse('https://example.test/'),'https://other.test/poll'),throwsA(isA<CloudException>()));}finally{b.cancel();}
  });
}
