import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:video_player/video_player.dart';
import 'sound_catalog.dart';

/// WAV samples use the same synthesis as the native export mixer.
/// Playback deliberately uses the already-working video_player plugin,
/// not the custom Android MethodChannel.
const sampleRate = 44100;
const sampleSeconds = .22;
const soundKinds = ['pop','click','chime','whoosh'];

Uint8List makeSoundWav(String kind) {
  if (!soundKinds.contains(kind)) {
    throw ArgumentError.value(kind, 'kind');
  }
  final frames=(sampleRate*sampleSeconds).round();
  final data=ByteData(44+frames*2);
  void tag(int offset,String text) {
    for(var i=0;i<text.length;i++){data.setUint8(offset+i,text.codeUnitAt(i));}
  }
  void u16(int o,int n)=>data.setUint16(o,n,Endian.little);
  void u32(int o,int n)=>data.setUint32(o,n,Endian.little);
  tag(0,'RIFF');u32(4,36+frames*2);tag(8,'WAVE');tag(12,'fmt ');
  u32(16,16);u16(20,1);u16(22,1);u32(24,sampleRate);
  u32(28,sampleRate*2);u16(32,2);u16(34,16);tag(36,'data');u32(40,frames*2);
  for(var i=0;i<frames;i++){
    final t=i/sampleRate;
    final env=math.min(1.0,t/.004)*math.max(0.0,math.min(1.0,(sampleSeconds-t)/.025));
    double x;
    switch(kind){
      case 'pop': x=math.sin(2*math.pi*(720*t-1250*t*t))*math.exp(-t*24);break;
      case 'click': x=(math.sin(2*math.pi*1800*t)*.65+math.sin(2*math.pi*2900*t)*.35)*math.exp(-t*65);break;
      case 'chime': x=(math.sin(2*math.pi*880*t)*.65+math.sin(2*math.pi*1320*t)*.35)*math.exp(-t*12);break;
      default:
        final noise=((i*1103515245+12345)&0x7fffffff)/1073741824.0-1;
        x=(noise*.55+math.sin(2*math.pi*(250*t+2200*t*t))*.45)*math.sin(math.pi*t/sampleSeconds);
    }
    data.setInt16(44+2*i,(32767*.60*env*x).round().clamp(-32768,32767).toInt(),Endian.little);
  }
  return data.buffer.asUint8List();
}

class SoundPreview {
  Directory? _directory;
  final Map<String,VideoPlayerController> _players={};
  Future<void> _queue=Future.value();
  bool _closed=false;
  int _epoch=0;

  Future<void> play(String kind,double volume) {
    final epoch=_epoch;
    final job=_queue.then((_) async {
      if(_closed||epoch!=_epoch||volume<=0||kind=='none')return;
      var p=_players[kind];
      if(p==null){
        if(_players.length>=6){
          final oldest=_players.keys.first;
          await _players.remove(oldest)?.dispose();
        }
        final entry=studioSound(kind);
        if(entry.id=='none')throw ArgumentError.value(kind);
        final asset=entry.asset;
        final options=VideoPlayerOptions(mixWithOthers:true);
        final VideoPlayerController candidate;
        if(asset!=null){
          candidate=VideoPlayerController.asset(asset,videoPlayerOptions:options);
        }else{
          _directory??=await Directory.systemTemp.createTemp('khatoon-sfx-');
          final file=File('${_directory!.path}/$kind.wav');
          await file.writeAsBytes(makeSoundWav(kind),flush:true);
          candidate=VideoPlayerController.file(file,videoPlayerOptions:options);
        }
        try {
          await candidate.initialize().timeout(const Duration(seconds:5));
          if(candidate.value.hasError)throw StateError(candidate.value.errorDescription??'Audio initialization failed');
          p=candidate;_players[kind]=candidate;
        }catch(_){await candidate.dispose();rethrow;}
      }
      if(_closed||epoch!=_epoch)return;
      await p.pause();
      await p.seekTo(Duration.zero);
      await p.setVolume(volume.clamp(0.0,1.0).toDouble());
      if(_closed||epoch!=_epoch)return;
      await p.play();
      if(p.value.hasError)throw StateError(p.value.errorDescription??'Audio playback failed');
    });
    _queue=job.then<void>((_) {},onError:(Object e,StackTrace s){});
    return job;
  }

  Future<void> stopAll(){
    _epoch++;
    final job=_queue.then((_)async{
      for(final p in _players.values){try{await p.pause();await p.seekTo(Duration.zero);}catch(_){}}
    });
    _queue=job.then<void>((_) {},onError:(Object e,StackTrace s){});
    return job;
  }

  Future<void> dispose() async {
    _closed=true;
    await _queue;
    for(final p in _players.values){await p.dispose();}
    _players.clear();
    final dir=_directory;
    if(dir!=null&&await dir.exists()){await dir.delete(recursive:true);}
  }
}
