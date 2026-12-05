import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:khatoon_table_studio/local_project_store.dart';
import 'package:khatoon_table_studio/table_model.dart';
import 'package:khatoon_table_studio/spatial_caption.dart';

void main(){
 test('project and copied video survive a new store instance',()async{
  final root=await Directory.systemTemp.createTemp('khatoon-project-test-');
  try{
   final source=File('${root.path}/original.mp4')..writeAsBytesSync([1,2,3]);
   final directory=Directory('${root.path}/private');
   final store=LocalProjectStore(directory);
   final video=await store.copyVideo(source.path);
   final first=TableDraft(30)..title='جدول اول';
   final second=first.newStyledTable(12)..title='جدول دوم';
   second.rows[0][0].text='همو';
   second.spatial.cues.add(SpatialCue('هترو',12,14));
   store.save({'schema':1,'video':video.path,'tables':[first.toJson(),second.toJson()],'activeTable':1,'position':15.6,'spatial':second.spatial.toJson()});
   final restored=LocalProjectStore(directory).read()!;
   expect(restored['position'],15.6);expect(restored['activeTable'],1);
   final tables=(restored['tables'] as List).map((x)=>TableDraft.fromJson(Map<String,dynamic>.from(x as Map),30)).toList();
   expect(tables[0].title,'جدول اول');expect(tables[1].rows[0][0].text,'همو');
   expect(SpatialTrack.fromJson(restored['spatial'],30).cues.single.text,'هترو');
   expect(await video.readAsBytes(),[1,2,3]);expect(await source.exists(),true);
   final next=await store.copyVideo(source.path);
   // A copied but uncommitted import does not replace the previous manifest.
   expect(LocalProjectStore(directory).read()!['video'],video.path);
   store.save({...restored,'video':next.path});
   await store.pruneVideos(next.path);
   expect(await video.exists(),false);expect(await next.exists(),true);expect(await source.exists(),true);
  }finally{await root.delete(recursive:true);}
 });
}
