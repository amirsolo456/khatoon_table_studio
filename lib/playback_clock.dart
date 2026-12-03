import 'dart:math' as math;

/// Monotonic interpolation between real player position samples. The cap
/// prevents the overlay running far ahead of stalled/slow native playback.
class PlaybackClock {
  double _position=0, _sampleTime=0, _last=0;
  static const maxLead=.18;
  void reset(double position,double now) {
    _position=position;_sampleTime=now;_last=position;
  }
  void observe(double position,double now) {
    _position=position;_sampleTime=now;
  }
  double frame(double now,double duration) {
    final estimate=_position+math.min(maxLead,math.max(0.0,now-_sampleTime));
    _last=math.max(_last,estimate).clamp(0.0,duration).toDouble();
    return _last;
  }
}
double smoothProgress(double elapsed,double duration) {
  final u=(elapsed/duration).clamp(0.0,1.0).toDouble();
  return u*u*(3-2*u);
}
double remainingPixels(double distance,double elapsed,double duration) =>
    distance*(1-smoothProgress(elapsed,duration));
