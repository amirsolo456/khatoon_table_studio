import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:khatoon_table_studio/persian_fonts.dart';
import 'package:khatoon_table_studio/table_model.dart';

void main(){
 TestWidgetsFlutterBinding.ensureInitialized();
 test('font catalog assets and licenses are packaged',()async{
  expect(persianFonts.length,19);
  for(final font in persianFonts){
   final bytes=await rootBundle.load(font.asset);
   expect(bytes.lengthInBytes,greaterThan(10000),reason:font.id);
   if(font.hasBold)expect((await rootBundle.load('assets/fonts/'+font.id+'-bold.ttf')).lengthInBytes,greaterThan(10000));
   expect((await rootBundle.loadString('assets/fonts/licenses/'+font.id+'.txt')).length,greaterThan(500));
  }
 });
 test('independent font and group fallback round trip',(){
  final d=TableDraft(20)..headerFontFamily='lalezar'..cellFontFamily='sahel';
  const a=TrackId(0,0),b=TrackId(0,1),c=TrackId(1,0);
  d.textClip(a).fontFamily='shabnam';
  final e=TableDraft.fromJson(d.toJson(),20);
  expect(e.trackFontFamily(a),'shabnam');expect(e.trackFontFamily(b),'lalezar');expect(e.trackFontFamily(c),'sahel');
  e.textClip(a).fontFamily=null;expect(e.trackFontFamily(a),'lalezar');
  e.cellFontFamily='invalid';e.normalize(20);expect(e.cellFontFamily,defaultPersianFont);
 });
}
