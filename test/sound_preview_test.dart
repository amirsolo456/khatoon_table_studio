import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:khatoon_table_studio/sound_preview.dart';
void main(){
 test('all effects are valid non-silent 16-bit mono PCM WAV',(){
   for(final kind in soundKinds){
     final b=makeSoundWav(kind),d=ByteData.sublistView(b);
     expect(String.fromCharCodes(b.take(4)),'RIFF');
     expect(String.fromCharCodes(b.sublist(8,12)),'WAVE');
     expect(d.getUint32(4,Endian.little),b.length-8);
     expect(d.getUint16(22,Endian.little),1);
     expect(d.getUint32(24,Endian.little),44100);
     expect(d.getUint16(34,Endian.little),16);
     expect(d.getUint32(40,Endian.little),b.length-44);
     expect(b.sublist(44).any((v)=>v!=0),true);
   }
 });
 test('unknown sound is rejected',()=>expect(()=>makeSoundWav('invalid'),throwsArgumentError));
}
