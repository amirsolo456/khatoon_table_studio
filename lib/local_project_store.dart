import 'dart:convert';
import 'dart:io';

/// One recoverable local editing project. Metadata commits atomically only
/// after the corresponding video is fully copied into private app storage.
class LocalProjectStore {
  final Directory directory;
  LocalProjectStore(this.directory);
  File get manifest=>File('${directory.path}/project.json');
  File get temporary=>File('${directory.path}/project.json.tmp');
  String? _lastJson;

  Map<String,dynamic>? read(){
    if(!manifest.existsSync())return null;
    final raw=manifest.readAsStringSync();
    final data=jsonDecode(raw);
    if(data is! Map<String,dynamic>||data['schema']!=1)throw const FormatException('نسخه پروژه نامعتبر است');
    _lastJson=raw;
    return data;
  }

  void save(Map<String,dynamic> data){
    final raw=jsonEncode(data);
    if(raw==_lastJson&&manifest.existsSync())return;
    directory.createSync(recursive:true);
    temporary.writeAsStringSync(raw,flush:true);
    temporary.renameSync(manifest.path);
    _lastJson=raw;
  }

  Future<File> copyVideo(String source)async{
    await directory.create(recursive:true);
    final extension=RegExp(r'\.[a-zA-Z0-9]{1,8}$').firstMatch(source)?.group(0)??'.mp4';
    final target=File('${directory.path}/video-${DateTime.now().microsecondsSinceEpoch}$extension');
    final partial=File('${target.path}.part');
    try{
      await File(source).copy(partial.path);
      if(await partial.length()==0)throw const FileSystemException('فیلم خالی است');
      return await partial.rename(target.path);
    }finally{
      if(await partial.exists())await partial.delete();
    }
  }

  bool ownsVideo(String path){
    final name=path.split(Platform.pathSeparator).last;
    return path== '${directory.path}/$name'&&RegExp(r'^video-[0-9]+\.[a-zA-Z0-9]{1,8}$').hasMatch(name);
  }

  /// Only discard superseded private copies, never the gallery original.
  Future<void> pruneVideos(String keep)async{
    if(!ownsVideo(keep)||!await directory.exists())return;
    await for(final item in directory.list(followLinks:false)){
      if(item is File&&item.path!=keep&&ownsVideo(item.path)){
        try{await item.delete();}catch(_){}
      }
    }
  }
}
