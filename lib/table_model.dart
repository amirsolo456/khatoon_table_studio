import 'dart:math' as math;

double bounded(num value, double min, double max) => value.isFinite ? value.clamp(min, max).toDouble() : min;
double number(dynamic v, double fallback) => v is num && v.isFinite ? v.toDouble() : fallback;
class TableCellData {
  String text;
  double _at;
  bool followsHeader;
  TableCellData([this.text = '', double at = 0, this.followsHeader = false]) : _at = at;
  double get at => _at;
  set at(double value) { _at = value; followsHeader = false; }
  void inherit(double value) { _at = value; followsHeader = true; }
  void clampTime(double start, double end) { _at = bounded(_at, start, end); }
  Map<String, dynamic> toJson() => {'text': text, 'at': at, 'followsHeader': followsHeader};
}
const revealAnimations = ['none','fade','zoom','up','right','wipe'];
const revealSounds = ['none','pop','click','chime','whoosh'];
const textColors = [0xffffd66a,0xffffffff,0xff000000,0xff66e6c0,0xff7dd3fc,0xffff8585,0xffffb86b];
class TableDraft {
  String headerAnimation = 'fade', headerSound = 'none';
  double headerAnimationDuration = .65, headerSoundVolume = .4;
  double headerFontSize = 48, cellFontSize = 40;
  int headerColor = 0xffffd66a, cellColor = 0xffffffff;
  bool headerBold = true, cellBold = true;
  String animation = 'fade', sound = 'none';
  double animationDuration = .65, cornerRadius = .035, soundVolume = .4;
  String title = '', reason = '';
  bool needed = true;
  double start = 0, end, x = .05, y = .12, w = .9, h = .35, opacity = .82;
  final List<String> headers = [];
  final List<double> headerTimes = [];
  final List<List<TableCellData>> rows = [];
  TableDraft(double duration, {int rowCount = 3, int columnCount = 3}) : end = duration { resize(rowCount, columnCount); }
  void resize(int rowCount, int columnCount) {
    final r = rowCount.clamp(1, 10).toInt(), c = columnCount.clamp(1, 5).toInt();
    while (headers.length < c) { headers.add(''); headerTimes.add(start); }
    if (headers.length > c) { headers.removeRange(c, headers.length); headerTimes.removeRange(c, headerTimes.length); }
    while (rows.length < r) { rows.add([]); }
    if (rows.length > r) { rows.removeRange(r, rows.length); }
    for (final row in rows) {
      while (row.length < c) { row.add(TableCellData('', headerTimes[row.length], true)); }
      if (row.length > c) { row.removeRange(c, row.length); }
    }
  }
  /// Translate and uniformly scale the table about a moving touch focal point.
  /// Focal coordinates are fractions of the video; scale is measured in screen
  /// pixels so portrait and landscape previews behave identically.
  void transformGeometry({
    required double oldFocusX, required double oldFocusY,
    required double newFocusX, required double newFocusY,
    required double scale,
  }) {
    if (!scale.isFinite || scale <= 0 ||
        !oldFocusX.isFinite || !oldFocusY.isFinite ||
        !newFocusX.isFinite || !newFocusY.isFinite) { return; }
    final minScale = math.max(.15 / w, .08 / h);
    final maxScale = math.min(1 / w, 1 / h);
    final factor = bounded(scale, math.min(minScale, maxScale), maxScale);
    final newW = bounded(w * factor, .15, 1);
    final newH = bounded(h * factor, .08, 1);
    // Keep the content beneath the fingers fixed relative to their midpoint.
    final newX = newFocusX + (x - oldFocusX) * (newW / w);
    final newY = newFocusY + (y - oldFocusY) * (newH / h);
    w = newW; h = newH;
    x = bounded(newX, 0, 1 - w);
    y = bounded(newY, 0, 1 - h);
  }
  void setHeaderTime(int column, double value) {
    headerTimes[column] = bounded(value, start, end);
    for (final row in rows) {
      if (row[column].followsHeader) { row[column].inherit(headerTimes[column]); }
    }
  }
  Iterable<double> get headerRevealTimes sync* {
    for (var c=0;c<headers.length;c++) {
      if (headers[c].trim().isNotEmpty) { yield headerTimes[c]; }
    }
  }
  Iterable<double> get cellRevealTimes sync* {
    for (final row in rows) {
      for (final cell in row) {
        if (cell.text.trim().isNotEmpty) { yield cell.at; }
      }
    }
  }
  Iterable<double> get revealTimes sync* {
    for (var c=0;c<headers.length;c++) {
      if (headers[c].trim().isNotEmpty) { yield headerTimes[c]; }
    }
    for (final row in rows) {
      for (final cell in row) {
        if (cell.text.trim().isNotEmpty) { yield cell.at; }
      }
    }
  }
  void normalize(double duration) {
    start = bounded(start, 0, duration); end = bounded(end, start, duration);
    w = bounded(w, .15, 1); h = bounded(h, .08, 1);
    x = bounded(x, 0, 1-w); y = bounded(y, 0, 1-h);
    opacity = bounded(opacity, .1, 1);
    animationDuration = bounded(animationDuration, .1, 2.5);
    cornerRadius = bounded(cornerRadius, 0, .45);
    soundVolume = bounded(soundVolume, 0, 1);
    if (!revealAnimations.contains(animation)) { animation = 'fade'; }
    if (!revealSounds.contains(sound)) { sound = 'none'; }
    if (!revealAnimations.contains(headerAnimation)) { headerAnimation = 'fade'; }
    if (!revealSounds.contains(headerSound)) { headerSound = 'none'; }
    headerAnimationDuration = bounded(headerAnimationDuration,.1,2.5);
    headerSoundVolume = bounded(headerSoundVolume,0,1);
    headerFontSize = bounded(headerFontSize,15,95);
    cellFontSize = bounded(cellFontSize,15,95);
    if (!textColors.contains(headerColor)) { headerColor = 0xffffd66a; }
    if (!textColors.contains(cellColor)) { cellColor = 0xffffffff; }
    for (var c=0;c<headers.length;c++) {
      setHeaderTime(c, headerTimes[c]);
      for (final row in rows) { row[c].clampTime(start, end); }
    }
  }
  factory TableDraft.fromJson(Map<String, dynamic> j, double duration) {
    final hs = j['headers'] is List ? j['headers'] as List : [];
    final rs = j['rows'] is List ? j['rows'] as List : [];
    final m = TableDraft(duration, rowCount: math.max(1, rs.length), columnCount: math.max(1, hs.length));
    m.title = j['title']?.toString() ?? ''; m.reason = j['reason']?.toString() ?? ''; m.needed = j['needed'] != false;
    m.start = number(j['start'], 0); m.end = number(j['end'], duration);
    m.x = number(j['x'], .05); m.y = number(j['y'], .12); m.w = number(j['w'], .9); m.h = number(j['h'], .35); m.opacity = number(j['opacity'], .82);
    final ht = j['headerTimes'] is List ? j['headerTimes'] as List : [];
    for (var c=0; c<m.headers.length; c++) {
      if (c<hs.length) { m.headers[c]=hs[c]?.toString()??''; }
      m.headerTimes[c]=c<ht.length?number(ht[c],m.start):m.start;
    }
    for (var r=0; r<math.min(rs.length,m.rows.length); r++) {
      final row=rs[r]; if (row is! List) { continue; }
      for(var c=0;c<math.min(row.length,m.headers.length);c++) { final v=row[c]; if(v is Map) { final follows=v['followsHeader']==true||v['at'] is! num; m.rows[r][c]=TableCellData(v['text']?.toString()??'',follows?m.headerTimes[c]:number(v['at'],m.headerTimes[c]),follows); } }
    }
    m.animation = j['animation']?.toString() ?? 'fade';
    m.sound = j['sound']?.toString() ?? 'none';
    m.animationDuration = number(j['animationDuration'], .65);
    m.cornerRadius = number(j['cornerRadius'], .035);
    m.soundVolume = number(j['soundVolume'], .4);
    m.headerAnimation = j['headerAnimation']?.toString() ?? m.animation;
    m.headerSound = j['headerSound']?.toString() ?? m.sound;
    m.headerAnimationDuration = number(j['headerAnimationDuration'],m.animationDuration);
    m.headerSoundVolume = number(j['headerSoundVolume'],m.soundVolume);
    m.headerFontSize = number(j['headerFontSize'],48);
    m.cellFontSize = number(j['cellFontSize'],40);
    m.headerColor = number(j['headerColor'],0xffffd66a).toInt();
    m.cellColor = number(j['cellColor'],0xffffffff).toInt();
    m.headerBold = j['headerBold'] != false;
    m.cellBold = j['cellBold'] != false;
    m.normalize(duration); return m;
  }
  Map<String,dynamic> toJson()=>{'title':title,'reason':reason,'needed':needed,'start':start,'end':end,'x':x,'y':y,'w':w,'h':h,'opacity':opacity,'animation':animation,'animationDuration':animationDuration,'cornerRadius':cornerRadius,'sound':sound,'soundVolume':soundVolume,'headerAnimation':headerAnimation,'headerAnimationDuration':headerAnimationDuration,'headerSound':headerSound,'headerSoundVolume':headerSoundVolume,'headerFontSize':headerFontSize,'cellFontSize':cellFontSize,'headerColor':headerColor,'cellColor':cellColor,'headerBold':headerBold,'cellBold':cellBold,'headers':headers,'headerTimes':headerTimes,'rows':rows.map((r)=>r.map((c)=>c.toJson()).toList()).toList()};
}
