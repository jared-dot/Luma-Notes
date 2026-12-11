import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_quill/quill_delta.dart';
import 'package:notes/attachment_layout.dart';
import 'package:notes/document_selection.dart';
import 'package:notes/spatial_editor.dart';

void main(){
  test('attachment insertion retains final list paragraph terminator',(){
    final original=[{'insert':'first'},{'insert':'\n','attributes':{'list':'ordered'}}];
    final inserted=insertAttachmentBlock(original,'image',5);
    expect(inserted.last['attributes'],{'list':'ordered'});
    expect(lunaAnchorOffset(inserted,'image'),0);
    expect(deltaLayoutText(removeAttachmentBlock(inserted,'image')),deltaLayoutText(original));
  });
  test('ordered marker count carries into the next page',(){
    final layout=SpatialTextLayout([{'insert':'next'},{'insert':'\n','attributes':{'list':'ordered'}}],const TextStyle(),TextDirection.ltr,orderedSeed:5);
    expect(layout.trailingOrdered,6);layout.dispose();
  });
  test('explicit object-inclusive edit removes selected unlocked anchor',(){
    final d=[{'insert':{'custom':jsonEncode({'luna-element':'image'})}},{'insert':'\nhello\n'}];
    final next=Delta.fromJson(d).compose(documentReplaceSelection(d,const TextSelection(baseOffset:0,extentOffset:7),includeObjects:{'image'})).toJson();
    expect(lunaAnchorOffset(next,'image'),isNull);expect(deltaLayoutText(next),'\n');
  });
}
