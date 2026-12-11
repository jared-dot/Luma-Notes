import 'dart:ui';
import 'package:flutter_test/flutter_test.dart';
import 'package:notes/settled_tiles.dart';
import 'package:notes/creative_board_model.dart';

void main() {
  test('zoom latch preserves geometry during pinch and uses a deadband after settling', () {
    final latch=TileZoomLatch();
    expect(latch.update(1,settle:false),1);
    expect(latch.update(4,settle:false),1);
    expect(latch.update(1.1,settle:true),1);
    expect(latch.update(4,settle:true),4);
    expect(latch.update(3.9,settle:true),4);
    expect(SettledTiles.settledSpan(12)*SettledTiles.resolution(12),lessThanOrEqualTo(SettledTiles.maxEdge));
  });
  test('navigation coarsens on substantial zoom-out and delays zoom-in', () {
    final latch=TileZoomLatch();
    expect(latch.navigate(4),4);
    expect(latch.navigate(3),4);
    expect(latch.navigate(2),2);
    expect(latch.navigate(4),2);
    expect(latch.update(4,settle:true),4);
  });
  test('active gesture locks the settled tile tier in both directions', () {
    final latch=TileZoomLatch();
    expect(latch.navigate(4),4);
    expect(latch.navigate(.25,hold:true),4);
    expect(latch.navigate(8,hold:true),4);
    expect(latch.update(.25,settle:true),.25);
  });
  test('hierarchical tiles coarsen at low physical scale and align to powers of two', () {
    expect(SettledTiles.settledSpan(8),64);
    expect(SettledTiles.settledSpan(4),128);
    expect(SettledTiles.settledSpan(2),256);
    expect(SettledTiles.settledSpan(.5),1024);
    expect(SettledTiles.settledSpan(.125),2048);
    for(final scale in [.125,.5,1.0,2.0,4.0,8.0,16.0,32.0]) {
      expect(SettledTiles.settledSpan(scale)*SettledTiles.resolution(scale),lessThanOrEqualTo(512));
    }
  });
  test('hierarchy preview crops core pixels without including guard pixels', () {
    const parent=Rect.fromLTWH(-256,-128,256,256);
    const child=Rect.fromLTWH(-128,0,128,128);
    expect(SettledTiles.previewSourceRect(parent,child,516,516),const Rect.fromLTRB(258,258,514,514));
    expect(SettledTiles.previewSourceRect(parent,parent,516,516),const Rect.fromLTRB(2,2,514,514));
  });
  test('hierarchy fallback paints only uncovered, non-overlapping regions', () {
    const core=Rect.fromLTWH(0,0,256,256);
    const topLeft=Rect.fromLTWH(0,0,128,128);
    const topRight=Rect.fromLTWH(128,0,128,128);
    const bottom=Rect.fromLTWH(0,128,256,128);
    expect(SettledTiles.uncoveredRegions(core,[topLeft,topRight]),[bottom]);
    expect(SettledTiles.uncoveredRegions(core,[topLeft,topRight,bottom]),isEmpty);
    expect(SettledTiles.uncoveredRegions(core,[core]),isEmpty);
    expect(SettledTiles.uncoveredRegions(core,[]),[core]);
  });
  test('tile allocation and memory estimate use bounded integer dimensions', () {
    expect(SettledTiles.pixelEdge(.1, .125), 1);
    expect(SettledTiles.pixelEdge(10.25, 2), 21);
    expect(SettledTiles.pixelEdge(512, 4), SettledTiles.maxEdge);
    expect(SettledTiles.estimatedBytes(const Size(10.25, 20), 2), 25 * 44 * 4);
    expect(SettledTiles.estimatedBytes(const Size(512, 512), 4), 772 * 772 * 4);
  });
  test('guard pixels surround the exact logical tile without changing its core', () {
    expect(SettledTiles.textureEdge(128, 4), 516);
    expect(SettledTiles.textureBounds(const Size(128,128),516,516),const Rect.fromLTRB(-.5,-.5,128.5,128.5));
  });
  test('screen-density cache tiers never exceed the physical tile edge', () {
    for(final scale in [.08,.15,.5,1.0,1.5,2.0,3.0,6.0,12.0,24.0,32.0]) {
      final resolution=SettledTiles.resolution(scale);
      expect(resolution,greaterThanOrEqualTo(scale));
      expect(SettledTiles.span(scale)*resolution,lessThanOrEqualTo(SettledTiles.maxEdge));
    }
  });
  test('resolution hysteresis reuses nearby zoom levels', () {
    expect(SettledTiles.retainedResolution(2.1, 2), 2);
    expect(SettledTiles.retainedResolution(1.9, 2), 2);
    expect(SettledTiles.retainedResolution(2.5, 2), 4);
    expect(SettledTiles.retainedResolution(.5, 2), .5);
  });
  test('append detection rejects erasure, reorder and replacements', () {
    final a=Object(), b=Object(), c=Object();
    expect(SettledTiles.isPrefix([a,b],[a,b,c],identical),isTrue);
    expect(SettledTiles.isPrefix([a,b],[a,b],identical),isTrue);
    expect(SettledTiles.isPrefix([a,b],[a],identical),isFalse);
    expect(SettledTiles.isPrefix([a,b],[b,a,c],identical),isFalse);
    expect(SettledTiles.isPrefix([a,b],[a,c],identical),isFalse);
  });
  test('completed board points are immutable and preserve serialized samples', () {
    final samples=[const Offset(.1,.2),const Offset(.9,.8)];
    final card=CreativeCard('ink','Ink','Ink',const Rect.fromLTWH(0,0,100,100),points:samples);
    final signature=card.pointSignature;
    samples.add(Offset.zero);
    expect(card.points.length,2);
    expect(card.pointSignature,signature);
    expect(()=>card.points.add(Offset.zero),throwsUnsupportedError);
    expect(CreativeCard.fromJson(card.toJson()).points,card.points);
  });
}
