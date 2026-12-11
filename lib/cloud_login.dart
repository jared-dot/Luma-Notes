import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';
import 'sync.dart';

bool temporaryLoginError(Object e)=>e is TimeoutException||e is SocketException||e is http.ClientException;
String loginError(Object e){if(e is CloudException)return e.message;if(e is HandshakeException)return 'TLS certificate verification failed. Check the server certificate and device clock.';if(e is TimeoutException)return 'The server did not respond before the timeout.';if(e is SocketException||e is http.ClientException){final text=e.toString().toLowerCase();return text.contains('host lookup')||text.contains('no address associated')?'DNS lookup failed. Check Tailscale and MagicDNS.':'Network connection interrupted. Check Tailscale and retry.';}if(e is FormatException||e is TypeError)return 'Invalid server address or unexpected server response.';return 'Unexpected login error (${e.runtimeType}).';}
Future<bool> openLoginBrowser(Uri uri)async{try{if(await launchUrl(uri,mode:LaunchMode.inAppBrowserView))return true;}catch(_){}return launchUrl(uri,mode:LaunchMode.externalApplication);}
/// Nextcloud Login Flow v2. Retain the poll token throughout temporary failures.
class BrowserLogin {
  BrowserLogin({http.Client? client}) : _client=client??http.Client();
  final http.Client _client;
  bool _cancelled=false;
  void cancel(){if(_cancelled)return;_cancelled=true;_client.close();}
  void _check(){if(_cancelled)throw CloudException('Sign-in cancelled.');}
  static Uri sameOrigin(Uri base,String value){
    final u=base.resolve(value);
    if(u.scheme!='https'||u.origin!=base.origin||u.userInfo.isNotEmpty||u.hasFragment)throw CloudException('Nextcloud returned a different server address. Enter the canonical HTTPS address.');
    return u;
  }
  Future<http.Response> _post(Uri uri,{Map<String,String>? fields}) async {
    _check();
    final req=http.Request('POST',uri)..followRedirects=false;
    req.headers.addAll({'User-Agent':'Luna Notes/1.0.7','Accept':'application/json'});
    if(fields!=null)req.bodyFields=fields;
    return http.Response.fromStream(await _client.send(req).timeout(const Duration(seconds:25))).timeout(const Duration(seconds:25));
  }
  Future<CloudConfig> run(String server,{required void Function(Uri) onBrowser,Future<bool> Function(Uri)? openBrowser,void Function(String)? onStatus,Duration pollInterval=const Duration(seconds:3)}) async {
    final base=Uri.parse('${CloudConfig.normalizeServer(server)}/');
    final start=await _post(base.resolve('index.php/login/v2')); 
    if(start.statusCode!=200)throw CloudException('Start browser sign-in failed (HTTP ${start.statusCode}). Check the Nextcloud base URL.');
    final data=jsonDecode(utf8.decode(start.bodyBytes)) as Map;
    final poll=data['poll'] as Map;
    final endpoint=sameOrigin(base,poll['endpoint'] as String);
    final login=sameOrigin(base,data['login'] as String);
    final token=poll['token'] as String;
    _check();onBrowser(login);
    final opened=await (openBrowser??openLoginBrowser)(login);
    if(!opened)throw CloudException('Could not open your browser. Try manual app-password sign-in.');
    final deadline=DateTime.now().add(const Duration(minutes:10));
    while(DateTime.now().isBefore(deadline)){
      await Future<void>.delayed(pollInterval);_check();
      http.Response r;
      try{r=await _post(endpoint,fields:{'token':token});}catch(e){_check();if(!temporaryLoginError(e))rethrow;onStatus?.call('Waiting for connection — ${loginError(e)}');continue;}_check();
      if(r.statusCode==429||r.statusCode>=500){onStatus?.call('Server temporarily unavailable (HTTP ${r.statusCode}); retrying…');continue;}
      onStatus?.call('Waiting for browser authorization…');
      if(r.statusCode==404)continue;
      if(r.statusCode!=200)throw CloudException('Browser authorization failed (HTTP ${r.statusCode}). Try signing in again.');
      final c=jsonDecode(utf8.decode(r.bodyBytes)) as Map;
      final canonical=sameOrigin(base,c['server'] as String);
      return CloudConfig(canonical.toString(),c['loginName'] as String,c['appPassword'] as String);
    }
    throw CloudException('Browser authorization timed out. Try again.');
  }
}
