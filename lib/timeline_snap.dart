import 'dart:math' as math;

class TimelineScale {
  static const minZoom=8.0, maxZoom=16000.0;
  static const divisions=<double>[.001,.002,.005,.01,.02,.05,.1,.2,.5,1,2,5,10,20,30,60,120,300,600,1800,3600];
  final double pixelsPerSecond;
  const TimelineScale(this.pixelsPerSecond);
  double get step=>divisions.firstWhere((v)=>v*pixelsPerSecond>=12,orElse:()=>divisions.last);
  int get majorEvery{
    for(final v in divisions){
      final ratio=v/step;
      if(ratio>=1&&(ratio-ratio.round()).abs()<1e-7&&v*pixelsPerSecond>=48)return ratio.round();
    }
    return math.max(1,(48/(step*pixelsPerSecond)).ceil());
  }
  static String label(double seconds){
    if(seconds<1)return '${(seconds*1000).round()} ms';
    return '${seconds.toStringAsFixed(0)} s';
  }
  static String time(double seconds)=>'${seconds.toStringAsFixed(3)}s';
}

class SnapAnchor {
  final double time;
  final String label;
  const SnapAnchor(this.time,this.label);
}
class SnapResult {
  final double time;
  final String label;
  final bool magnetic;
  const SnapResult(this.time,this.label,{this.magnetic=false});
}

/// Grid quantization and nearby magnetic alignment use the same time scale
/// as the ruler. Never select a candidate outside the permitted trim range.
SnapResult resolveSnap({
  required double raw,required double min,required double max,
  required TimelineScale scale,required bool enabled,
  Iterable<SnapAnchor> anchors=const [],
}){
  final value=raw.clamp(min,max).toDouble();
  if(!enabled)return SnapResult(value,'آزاد');
  final step=scale.step;
  final tolerance=8/scale.pixelsPerSecond;
  SnapAnchor? closest;
  var best=double.infinity;
  for(final anchor in [...anchors,SnapAnchor(min,'حد شروع'),SnapAnchor(max,'حد پایان')]){
    if(!anchor.time.isFinite||anchor.time<min||anchor.time>max)continue;
    final distance=(anchor.time-raw).abs();
    if(distance<=tolerance&&distance<best){
      best=distance;closest=anchor;
    }
  }
  if(closest!=null)return SnapResult(closest.time,closest.label,magnetic:true);
  // Integer grid indices avoid accumulation errors, including at 1 ms.
  final first=(min/step-1e-8).ceil(),last=(max/step+1e-8).floor();
  if(first>last)return SnapResult(value,'محدوده');
  final tick=(value/step).round().clamp(first,last).toInt();
  final grid=((tick*step)*1000000).round()/1000000;
  return SnapResult(grid.clamp(min,max).toDouble(),'خط‌کش');
}
