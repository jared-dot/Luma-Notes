import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:notes/editor.dart';
import 'package:notes/main.dart' as app;
import 'package:notes/model.dart';
import 'package:notes/sync.dart';

void main(){
  test('dark theme has readable icon and text colors',(){
    final vault=Vault(File('unused-vault.json'));
    final dark=app.themeFor(vault,true);
    expect(dark.brightness,Brightness.dark);
    expect(dark.iconTheme.color!.computeLuminance(),greaterThan(.65));
    expect(dark.textTheme.bodyMedium!.color!.computeLuminance(),greaterThan(.65));
    expect(app.themeFor(vault,false).iconTheme.color!.computeLuminance(),lessThan(.1));
  });
  testWidgets('PDF redraw and dark mode retain the same decoded image provider',(tester)async{
    const png='iVBORw0KGgoAAAANSUhEUgAAAAIAAAACCAIAAAD91JpzAAAAFklEQVR4nGP8//8/AwMDEwMDAwMDAwAkBgMB/DXemwAAAABJRU5ErkJggg==';
    Widget page(bool dark)=>MaterialApp(home:Center(child:SizedBox(width:100,height:100,child:PdfPageRaster(data:png,dark:dark))));
    // The PDF now shares the asynchronous attachment decode pool. Start the
    // worker in the real async zone and wait for its actual future, not a delay.
    final builder=find.byType(FutureBuilder<ImageProvider>);
    final decoded=await tester.runAsync(() async {
      await tester.pumpWidget(page(false));
      return await tester.widget<FutureBuilder<ImageProvider>>(builder).future!
          .timeout(const Duration(seconds:15));
    });
    expect(decoded,isNotNull);
    await tester.pump();
    expect(find.byType(Image),findsOneWidget);
    final first=tester.widget<Image>(find.byType(Image)).image;
    expect(first,same(decoded));
    final pending=tester.widget<FutureBuilder<ImageProvider>>(builder).future;
    await tester.pumpWidget(page(false));
    expect(tester.widget<FutureBuilder<ImageProvider>>(builder).future,same(pending));
    expect(tester.widget<Image>(find.byType(Image)).image,same(first));
    await tester.pumpWidget(page(true));
    expect(tester.widget<FutureBuilder<ImageProvider>>(builder).future,same(pending));
    expect(tester.widget<Image>(find.byType(Image)).image,same(first));
    expect(find.descendant(of:find.byType(PdfPageRaster),matching:find.byType(ColorFiltered)),findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  test('DNS error is retryable without exposing the private hostname',(){
    final e=http.ClientException('Failed host lookup: private.example.test');
    expect(isConnectionFailure(e),true);
    expect(syncFailureMessage(e),contains('DNS'));
    expect(syncFailureMessage(e),isNot(contains('private.example.test')));
    expect(isConnectionFailure(CloudException('HTTP 412')),false);
  });
}
