import 'sound_catalog.dart';
import 'dart:math' as math;
import 'persian_fonts.dart';
import 'spatial_caption.dart';

double bounded(num value, double min, double max) => value.isFinite ? value.clamp(min, max).toDouble() : min;
double number(dynamic v, double fallback) => v is num && v.isFinite ? v.toDouble() : fallback;
class TableCellData {
  String text;
  final TextClip clip=TextClip();
  double _at;
  bool followsHeader;
  TableCellData([this.text = '', double at = 0, this.followsHeader = false]) : _at = at;
  double get at => _at;
  set at(double value) { _at = value; followsHeader = false; }
  void inherit(double value) { _at = value; followsHeader = true; }
  void clampTime(double start, double end) { _at = bounded(_at, start, end); }
  Map<String, dynamic> toJson() => {'text': text, 'at': at, 'followsHeader': followsHeader,'clip':clip.toJson()};
}
const revealAnimations = ['none','fade','zoom','up','right','wipe'];
const tableAnimations = ['none','fade','zoom','bottom','top','right','left','wipe'];
class TableMotion {
  final bool visible;
  final double entry, exit;
  const TableMotion(this.visible,this.entry,this.exit);
}
double easedUnit(double value) {
  final p=bounded(value,0,1);
  return p*p*(3-2*p);
}
final revealSounds = revealSoundIds;
const textColors = [0xffffd66a,0xffffffff,0xff000000,0xff66e6c0,0xff7dd3fc,0xffff8585,0xffffb86b];
const shadowColors = [0xff000000,0xffffffff,0xffffd66a,0xff66e6c0,0xff7dd3fc,0xffff8585,0xffffb86b];
/// Shadow offsets and blur are percentages of the actual fitted font size,
/// so preview scaling and exported video resolution do not change the style.
class TextShadowStyle {
  bool enabled = false;
  int color = 0xff000000;
  double opacity = .8, blur = 12, dx = 0, dy = 9;
  void normalize() {
    if(!shadowColors.contains(color)) color=0xff000000;
    opacity=bounded(opacity,0,1);
    blur=bounded(blur,0,40);
    dx=bounded(dx,-30,30);
    dy=bounded(dy,-30,30);
  }
  factory TextShadowStyle.fromJson(dynamic value) {
    final s=TextShadowStyle();
    if(value is Map){
      s.enabled=value['enabled']==true;
      s.color=number(value['color'],0xff000000).toInt();
      s.opacity=number(value['opacity'],.8);
      s.blur=number(value['blur'],12);
      s.dx=number(value['dx'],0);
      s.dy=number(value['dy'],9);
    }
    s.normalize();return s;
  }
  TextShadowStyle();
  Map<String,dynamic> toJson()=>{'enabled':enabled,'color':color,'opacity':opacity,'blur':blur,'dx':dx,'dy':dy};
}
/// Independent lifetime and optional overrides for one text track.
class TextClip {
  double? end, entryDuration, fontSize;
  String? entryAnimation,fontFamily;
  TextShadowStyle? shadow;
  String exitAnimation='none';
  double exitDuration=.4;
  int? color;
  bool? bold;
  void normalize(double duration){
    shadow?.normalize();
    if(!validPersianFont(fontFamily))fontFamily=null;
    if(end!=null)end=bounded(end!,0,duration);
    if(entryAnimation!=null&&!tableAnimations.contains(entryAnimation)&&entryAnimation!='up')entryAnimation=null;
    if(!tableAnimations.contains(exitAnimation)&&exitAnimation!='up')exitAnimation='none';
    if(entryDuration!=null)entryDuration=bounded(entryDuration!,.1,2.5);
    exitDuration=bounded(exitDuration,.1,2.5);
    if(fontSize!=null)fontSize=bounded(fontSize!,15,95);
    if(color!=null&&!textColors.contains(color))color=null;
  }
  void read(dynamic value){
    if(value is! Map)return;
    end=value['end'] is num?number(value['end'],0):null;
    entryAnimation=value['entryAnimation'] is String?value['entryAnimation'] as String:null;
    entryDuration=value['entryDuration'] is num?number(value['entryDuration'],.65):null;
    exitAnimation=value['exitAnimation']?.toString()??'none';
    exitDuration=number(value['exitDuration'],.4);
    fontSize=value['fontSize'] is num?number(value['fontSize'],40):null;
    color=value['color'] is num?number(value['color'],0xffffffff).toInt():null;
    bold=value['bold'] is bool?value['bold'] as bool:null;
    fontFamily=value['fontFamily'] is String&&validPersianFont(value['fontFamily'] as String)?value['fontFamily'] as String:null;
    shadow=value['shadow'] is Map?TextShadowStyle.fromJson(value['shadow']):null;
  }
  Map<String,dynamic> toJson()=>{'end':end,'entryAnimation':entryAnimation,'entryDuration':entryDuration,'exitAnimation':exitAnimation,'exitDuration':exitDuration,'fontSize':fontSize,'color':color,'bold':bold,'fontFamily':fontFamily,'shadow':shadow?.toJson()};
}
class TrackId {
  final int row,col;
  const TrackId(this.row,this.col);
  bool get isTable=>row<0;
  bool get isHeader=>row==0;
  @override bool operator ==(Object other)=>other is TrackId&&row==other.row&&col==other.col;
  @override int get hashCode=>Object.hash(row,col);
}
class ClipWindow {
  final double start,end,entryDuration,exitDuration;
  final String entryAnimation,exitAnimation;
  ClipWindow(this.start,this.end,this.entryAnimation,double entrySeconds,this.exitAnimation,double exitSeconds):
    entryDuration=_effective(start,end,entryAnimation,entrySeconds,exitAnimation,exitSeconds,true),
    exitDuration=_effective(start,end,entryAnimation,entrySeconds,exitAnimation,exitSeconds,false);
  static double _effective(double start,double end,String a,double ad,String b,double bd,bool entry){
    final x=a=='none'?0.0:ad,y=b=='none'?0.0:bd,total=x+y;
    if(total<=0)return 0;
    return (entry?x:y)*bounded((end-start)/total,0,1);
  }
  TableMotion motionAt(double time,{bool guide=false}){
    if(guide)return const TableMotion(true,1,1);
    if(time<start||time>=end)return const TableMotion(false,0,0);
    return TableMotion(true,entryDuration<=0?1:easedUnit((time-start)/entryDuration),exitDuration<=0?1:easedUnit((end-time)/exitDuration));
  }
}
class TableDesign {
 final String id,name,grid;
 final int background,headerBackground,line,headerText,cellText;
 final double opacity,radius;
 final bool showTitle;
 const TableDesign(this.id,this.name,this.background,this.headerBackground,this.line,this.headerText,this.cellText,this.opacity,this.radius,this.grid,this.showTitle);
}
const tableDesigns=[
 TableDesign('classic','کلاسیک خاتون',0xff0e2329,0xff245359,0xff659a9e,0xffffd66a,0xffffffff,0.82,0.035,'full',true),
 TableDesign('borderless','بدون کادر بیرونی',0xff162329,0xff22343d,0xff8da4a9,0xffffffff,0xffffffff,0.65,0.04,'inner',false),
 TableDesign('floating','سرستون شناور',0xff162329,0xff22343d,0xff8da4a9,0xffffd66a,0xffffffff,0.72,0.05,'body',false),
 TableDesign('minimal','خطی مینیمال',0xff162329,0xff22343d,0xff8da4a9,0xffffffff,0xffffffff,0.38,0.03,'horizontal',false),
 TableDesign('light','روشن و ساده',0xfff5f6f7,0xffdce7eb,0xff9aaab0,0xff000000,0xff000000,0.95,0.05,'full',false),
 TableDesign('gold','مشکی و طلایی',0xff171717,0xff3d3223,0xffd5aa57,0xffffd66a,0xffffffff,0.92,0.08,'full',true),
 TableDesign('glass','شیشه‌ای',0xff142332,0xff314c60,0xffc7e9f4,0xffffffff,0xffffffff,0.36,0.13,'outline',false),
 TableDesign('text','فقط متن',0xff000000,0xff000000,0xff000000,0xffffd66a,0xffffffff,0.0,0,'none',false),
];
TableDesign designById(String id)=>tableDesigns.firstWhere((d)=>d.id==id,orElse:()=>tableDesigns.first);
class TableDraft {
 SpatialTrack spatial=SpatialTrack();
 bool tableVisible=true;
 String designId='classic';
 int? backgroundColorOverride,lineColorOverride;
 int get backgroundColor=>backgroundColorOverride??design.background;
 int get tableHeaderBackground=>backgroundColorOverride??design.headerBackground;
 int get lineColor=>lineColorOverride??design.line;
 static int? readTableColor(dynamic value)=>value is int&&value>=0&&value<=0xffffffff?(0xff000000|(value&0xffffff)):null;
 bool? showTitleOverride;
 bool get showTitle=>showTitleOverride??design.showTitle;
 double get transparency=>1-opacity;
 set transparency(double value){opacity=1-bounded(value,0,1);}
 void resetGeometry(){x=.05;y=.12;w=.9;h=.35;}
 TableDesign get design=>designById(designId);
 void applyDesign(String id){
  final p=designById(id);
  designId=p.id;showTitleOverride=null;backgroundColorOverride=null;lineColorOverride=null;opacity=p.opacity;cornerRadius=p.radius;headerColor=p.headerText;cellColor=p.cellText;
 }
 TextShadowStyle trackShadow(TrackId id)=>textClip(id).shadow??(id.isHeader?headerShadow:cellShadow);
  TextShadowStyle headerShadow=TextShadowStyle(), cellShadow=TextShadowStyle();
  String tableEntryAnimation='fade', tableExitAnimation='fade';
  double tableEntryDuration=.4, tableExitDuration=.4;
  double timelineDuration;
  // Entry begins at start. Exit finishes exactly at end. If the visibility
  // window is too short, shorten both transitions proportionally.
  double get _motionScale {
    final total=(tableEntryAnimation=='none'?0.0:tableEntryDuration)+(tableExitAnimation=='none'?0.0:tableExitDuration);
    return total<=0?1:bounded((end-start)/total,0,1);
  }
  double get effectiveEntryDuration=>tableEntryAnimation=='none'?0:tableEntryDuration*_motionScale;
  double get effectiveExitDuration=>tableExitAnimation=='none'?0:tableExitDuration*_motionScale;
  double get exitStart=>end-effectiveExitDuration;
  TableMotion motionAt(double time,{bool guide=false}) {
    if(guide)return const TableMotion(true,1,1);
    if(time<start||time>=end)return const TableMotion(false,0,0);
    final enter=effectiveEntryDuration,leave=effectiveExitDuration;
    return TableMotion(true,enter<=0?1:easedUnit((time-start)/enter),
        leave<=0?1:easedUnit((end-time)/leave));
  }
  String headerAnimation = 'fade', headerSound = 'none';
  double headerAnimationDuration = .65, headerSoundVolume = .4;
  String headerFontFamily=defaultPersianFont,cellFontFamily=defaultPersianFont;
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
  final List<TextClip> headerClips=[];
  final List<List<TableCellData>> rows = [];
  TableDraft(double duration, {int rowCount = 3, int columnCount = 3}) : timelineDuration=duration, end = duration { resize(rowCount, columnCount); }
  TableDraft newStyledTable(double at) {
    final begin=bounded(at,0,math.max(0.0,timelineDuration-.001));
    final copy=TableDraft.fromJson({...toJson(),'spatial':null},timelineDuration);
    copy.title='';copy.reason='';copy.tableVisible=true;
    copy.start=begin;copy.end=timelineDuration;
    for(var c=0;c<copy.headers.length;c++){
      copy.headers[c]='';copy.headerTimes[c]=begin;copy.headerClips[c].end=null;
      for(final row in copy.rows){
        row[c].text='';row[c].inherit(begin);row[c].clip.end=null;
      }
    }
    copy.normalize(timelineDuration);copy.spatial=spatial;
    return copy;
  }
  void resize(int rowCount, int columnCount) {
    final r = rowCount.clamp(1, 10).toInt(), c = columnCount.clamp(1, 5).toInt();
    while (headers.length < c) { headers.add(''); headerTimes.add(start); headerClips.add(TextClip()); }
    if (headers.length > c) { headers.removeRange(c, headers.length); headerTimes.removeRange(c, headerTimes.length); headerClips.removeRange(c,headerClips.length); }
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
    headerTimes[column] = bounded(value, start, timelineDuration);
    for (final row in rows) {
      if (row[column].followsHeader) { row[column].inherit(headerTimes[column]); }
    }
  }
  Iterable<TrackId> get tracks sync* {
    yield const TrackId(-1,0);
    for(var c=0;c<headers.length;c++)yield TrackId(0,c);
    for(var r=1;r<=rows.length;r++)for(var c=0;c<headers.length;c++)yield TrackId(r,c);
  }
  TextClip textClip(TrackId id)=>id.isHeader?headerClips[id.col]:rows[id.row-1][id.col].clip;
  String trackText(TrackId id)=>id.isTable?title:id.isHeader?headers[id.col]:rows[id.row-1][id.col].text;
  double trackStart(TrackId id)=>id.isTable?start:id.isHeader?headerTimes[id.col]:rows[id.row-1][id.col].at;
  double trackEnd(TrackId id)=>id.isTable?end:math.max(trackStart(id),textClip(id).end??end);
  String trackEntry(TrackId id)=>id.isTable?tableEntryAnimation:textClip(id).entryAnimation??(id.isHeader?headerAnimation:animation);
  double trackEntrySeconds(TrackId id)=>id.isTable?tableEntryDuration:textClip(id).entryDuration??(id.isHeader?headerAnimationDuration:animationDuration);
  String trackExit(TrackId id)=>id.isTable?tableExitAnimation:textClip(id).exitAnimation;
  double trackExitSeconds(TrackId id)=>id.isTable?tableExitDuration:textClip(id).exitDuration;
  ClipWindow window(TrackId id)=>ClipWindow(trackStart(id),trackEnd(id),trackEntry(id),trackEntrySeconds(id),trackExit(id),trackExitSeconds(id));
  String trackFontFamily(TrackId id)=>id.isTable?headerFontFamily:textClip(id).fontFamily??(id.isHeader?headerFontFamily:cellFontFamily);
  double trackFont(TrackId id)=>textClip(id).fontSize??(id.isHeader?headerFontSize:cellFontSize);
  int trackColor(TrackId id)=>textClip(id).color??(id.isHeader?headerColor:cellColor);
  bool trackBold(TrackId id)=>textClip(id).bold??(id.isHeader?headerBold:cellBold);
  bool trackAudible(TrackId id)=>trackText(id).trim().isNotEmpty&&trackStart(id)<math.min(trackEnd(id),end)&&trackStart(id)>=start;
  /// Start trims disconnect a cell from its header; end trims disconnect
  /// from the table end. A reset in the dialog restores inheritance.
  ({double min,double max}) trackBoundaryRange(TrackId id,bool entry){
    final minSpan=math.min(.001,timelineDuration);
    if(entry){
      final lo=id.isTable?0.0:start;
      return (min:lo,max:math.max(lo,trackEnd(id)-minSpan));
    }
    return (min:math.min(timelineDuration,trackStart(id)+minSpan),max:timelineDuration);
  }
  void setTrackBoundary(TrackId id,bool entry,double value){
    final range=trackBoundaryRange(id,entry);
    final v=bounded(value,range.min,range.max);
    if(entry){
      if(id.isTable){start=v;normalize(timelineDuration);}
      else if(id.isHeader){setHeaderTime(id.col,v);}
      else{rows[id.row-1][id.col].at=v;}
    }else{
      if(id.isTable){end=v;normalize(timelineDuration);}
      else{textClip(id).end=v;}
    }
  }
  Iterable<double> get headerRevealTimes sync* {
    for (var c=0;c<headers.length;c++) {
      if (trackAudible(TrackId(0,c))) { yield headerTimes[c]; }
    }
  }
  Iterable<double> get cellRevealTimes sync* {
    for(var r=0;r<rows.length;r++)for(var c=0;c<headers.length;c++){
      if(trackAudible(TrackId(r+1,c)))yield rows[r][c].at;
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
    timelineDuration=duration;
    start = bounded(start, 0, duration); end = bounded(end, start, duration);
    tableEntryDuration=bounded(tableEntryDuration,.1,2.5);
    tableExitDuration=bounded(tableExitDuration,.1,2.5);
    if(!tableAnimations.contains(tableEntryAnimation))tableEntryAnimation='fade';
    if(!tableAnimations.contains(tableExitAnimation))tableExitAnimation='fade';
    w = bounded(w, .15, 1); h = bounded(h, .08, 1);
    x = bounded(x, 0, 1-w); y = bounded(y, 0, 1-h);
    designId=design.id;
    backgroundColorOverride=readTableColor(backgroundColorOverride);
    lineColorOverride=readTableColor(lineColorOverride);
    opacity = bounded(opacity, 0, 1);
    animationDuration = bounded(animationDuration, .1, 2.5);
    cornerRadius = bounded(cornerRadius, 0, .45);
    soundVolume = bounded(soundVolume, 0, 1);
    if (!revealAnimations.contains(animation)) { animation = 'fade'; }
    if (!revealSounds.contains(sound)) { sound = 'none'; }
    if (!revealAnimations.contains(headerAnimation)) { headerAnimation = 'fade'; }
    if (!revealSounds.contains(headerSound)) { headerSound = 'none'; }
    headerAnimationDuration = bounded(headerAnimationDuration,.1,2.5);
    headerSoundVolume = bounded(headerSoundVolume,0,1);
    headerShadow.normalize();cellShadow.normalize();
    headerFontFamily=persianFont(headerFontFamily).id;cellFontFamily=persianFont(cellFontFamily).id;
    headerFontSize = bounded(headerFontSize,15,95);
    cellFontSize = bounded(cellFontSize,15,95);
    if (!textColors.contains(headerColor)) { headerColor = 0xffffd66a; }
    if (!textColors.contains(cellColor)) { cellColor = 0xffffffff; }
    for (var c=0;c<headers.length;c++) {
      setHeaderTime(c, headerTimes[c]);headerClips[c].normalize(duration);
      for (final row in rows) { row[c].clampTime(start, duration);row[c].clip.normalize(duration); }
    }
  }
  factory TableDraft.fromJson(Map<String, dynamic> j, double duration) {
    final hs = j['headers'] is List ? j['headers'] as List : [];
    final rs = j['rows'] is List ? j['rows'] as List : [];
    final m = TableDraft(duration, rowCount: math.max(1, rs.length), columnCount: math.max(1, hs.length));
    m.spatial=SpatialTrack.fromJson(j['spatial'],duration);
    m.tableVisible=j['tableVisible']!=false;
    m.designId=designById(j['designId']?.toString()??'classic').id;
    m.showTitleOverride=j['showTitleOverride'] is bool?j['showTitleOverride'] as bool:null;
    m.backgroundColorOverride=readTableColor(j['backgroundColorOverride']);
    m.lineColorOverride=readTableColor(j['lineColorOverride']);
    m.title = j['title']?.toString() ?? ''; m.reason = j['reason']?.toString() ?? ''; m.needed = j['needed'] != false;
    m.start = number(j['start'], 0); m.end = number(j['end'], duration);
    m.x = number(j['x'], .05); m.y = number(j['y'], .12); m.w = number(j['w'], .9); m.h = number(j['h'], .35); m.opacity = number(j['opacity'], .82);
    final ht = j['headerTimes'] is List ? j['headerTimes'] as List : [];
    final hc = j['headerClips'] is List ? j['headerClips'] as List : [];
    for (var c=0; c<m.headers.length; c++) {
      if (c<hs.length) { m.headers[c]=hs[c]?.toString()??''; }
      m.headerTimes[c]=c<ht.length?number(ht[c],m.start):m.start;
      if(c<hc.length)m.headerClips[c].read(hc[c]);
    }
    for (var r=0; r<math.min(rs.length,m.rows.length); r++) {
      final row=rs[r]; if (row is! List) { continue; }
      for(var c=0;c<math.min(row.length,m.headers.length);c++) { final v=row[c]; if(v is Map) { final follows=v['followsHeader']==true||v['at'] is! num; m.rows[r][c]=TableCellData(v['text']?.toString()??'',follows?m.headerTimes[c]:number(v['at'],m.headerTimes[c]),follows);m.rows[r][c].clip.read(v['clip']); } }
    }
    m.tableEntryAnimation=j['tableEntryAnimation']?.toString()??'fade';
    m.tableExitAnimation=j['tableExitAnimation']?.toString()??'fade';
    m.tableEntryDuration=number(j['tableEntryDuration'],.4);
    m.tableExitDuration=number(j['tableExitDuration'],.4);
    m.animation = j['animation']?.toString() ?? 'fade';
    m.sound = j['sound']?.toString() ?? 'none';
    m.animationDuration = number(j['animationDuration'], .65);
    m.cornerRadius = number(j['cornerRadius'], .035);
    m.soundVolume = number(j['soundVolume'], .4);
    m.headerAnimation = j['headerAnimation']?.toString() ?? m.animation;
    m.headerSound = j['headerSound']?.toString() ?? m.sound;
    m.headerAnimationDuration = number(j['headerAnimationDuration'],m.animationDuration);
    m.headerSoundVolume = number(j['headerSoundVolume'],m.soundVolume);
    m.headerFontFamily=persianFont(j['headerFontFamily']?.toString()).id;m.cellFontFamily=persianFont(j['cellFontFamily']?.toString()).id;
    m.headerFontSize = number(j['headerFontSize'],48);
    m.cellFontSize = number(j['cellFontSize'],40);
    m.headerColor = number(j['headerColor'],0xffffd66a).toInt();
    m.cellColor = number(j['cellColor'],0xffffffff).toInt();
    m.headerShadow=TextShadowStyle.fromJson(j['headerShadow']);
    m.cellShadow=TextShadowStyle.fromJson(j['cellShadow']);
    m.headerBold = j['headerBold'] != false;
    m.cellBold = j['cellBold'] != false;
    m.normalize(duration); return m;
  }
  Map<String,dynamic> toJson()=>{'spatial':spatial.toJson(),'tableVisible':tableVisible,'title':title,'reason':reason,'needed':needed,'start':start,'end':end,'x':x,'y':y,'w':w,'h':h,'opacity':opacity,'designId':designId,'showTitleOverride':showTitleOverride,'backgroundColorOverride':backgroundColorOverride,'lineColorOverride':lineColorOverride,'tableEntryAnimation':tableEntryAnimation,'tableExitAnimation':tableExitAnimation,'tableEntryDuration':tableEntryDuration,'tableExitDuration':tableExitDuration,'animation':animation,'animationDuration':animationDuration,'cornerRadius':cornerRadius,'sound':sound,'soundVolume':soundVolume,'headerAnimation':headerAnimation,'headerAnimationDuration':headerAnimationDuration,'headerSound':headerSound,'headerSoundVolume':headerSoundVolume,'headerFontFamily':headerFontFamily,'cellFontFamily':cellFontFamily,'headerFontSize':headerFontSize,'cellFontSize':cellFontSize,'headerColor':headerColor,'cellColor':cellColor,'headerBold':headerBold,'cellBold':cellBold,'headerShadow':headerShadow.toJson(),'cellShadow':cellShadow.toJson(),'headers':headers,'headerTimes':headerTimes,'headerClips':headerClips.map((c)=>c.toJson()).toList(),'rows':rows.map((r)=>r.map((c)=>c.toJson()).toList()).toList()};
}
