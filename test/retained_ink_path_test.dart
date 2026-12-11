import 'dart:ui';
import 'package:flutter_test/flutter_test.dart';
import 'package:notes/retained_ink_path.dart';

void main(){
  test('retained highlighter cache reuses paths and evicts least recently used',(){
    final cache=RetainedInkPathCache(maxEntries:2,maxSamples:10);
    Path build()=>Path()..moveTo(0,0)..lineTo(10,10);
    final a=cache.obtain('a',3,build);
    final b=cache.obtain('b',3,build);
    expect(identical(cache.obtain('a',3,build),a),isTrue);
    cache.obtain('c',3,build);
    expect(cache.length,2);
    expect(cache.sampleCount,6);
    expect(identical(cache.obtain('b',3,build),b),isFalse);
  });
  test('retained paths honor sample budget and memory pressure clear',(){
    final cache=RetainedInkPathCache(maxEntries:4,maxSamples:5);
    Path build()=>Path()..lineTo(3,4);
    cache.obtain('a',3,build);
    cache.obtain('b',3,build);
    expect(cache.length,1);
    expect(cache.sampleCount,3);
    final huge=cache.obtain('huge',6,build);
    expect(identical(cache.obtain('huge',6,build),huge),isFalse);
    expect(cache.sampleCount,3);
    cache.clear();
    expect(cache.length,0);
    expect(cache.sampleCount,0);
  });
}
