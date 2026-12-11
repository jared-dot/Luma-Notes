import 'package:flutter_test/flutter_test.dart';
import 'package:notes/native_ink.dart';
void main(){
  test('native ink retains ordered confirmed samples and pen-up point',(){
    expect(nativeInkPoints([20,10,.2,40,11,.7,60,12,.9],pageWidth:200),[[.1,10,.2],[.2,11,.7],[.3,12,.9]]);
  });
  test('native ink skips malformed samples and clamps pressure',(){
    expect(nativeInkPoints([10,20,0,double.nan,0,.5,30,40,2,99],pageWidth:100),[[.1,20,.08],[.3,40,1.0]]);
    expect(nativeInkPoints([1,2,.5],pageWidth:0),isEmpty);
  });
}
