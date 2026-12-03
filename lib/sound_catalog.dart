/// Built-in offline sound library. Stable ids are serialized in projects.
class StudioSound {
  final String id,name,category,extension;
  const StudioSound(this.id,this.name,this.category,this.extension);
  String? get asset=>extension.isEmpty?null:'assets/sounds/$id.$extension';
}
const studioSounds=<StudioSound>[
  StudioSound("none","بدون صدا","none",""),
  StudioSound("pop","پاپ کلاسیک","pop",""),
  StudioSound("click","کلیک کلاسیک","click",""),
  StudioSound("chime","زنگ کلاسیک","bell",""),
  StudioSound("whoosh","ووش کلاسیک","motion",""),
  StudioSound("soft_pop","پاپ نرم","pop","wav"),
  StudioSound("bubble_pop","پاپ حبابی","pop","wav"),
  StudioSound("camera_snap","شاتر دوربین","click","wav"),
  StudioSound("typewriter","ماشین تحریر","click","wav"),
  StudioSound("air_swipe","حرکت هوایی","motion","wav"),
  StudioSound("reverse_swipe","ووش معکوس","motion","wav"),
  StudioSound("bass_hit","ضربه بم","impact","wav"),
  StudioSound("success_bell","زنگ موفقیت","bell","wav"),
  StudioSound("price_ping","پینگ قیمت","bell","wav"),
  StudioSound("digital_blip","پینگ دیجیتال","pop","wav"),
  StudioSound("soft_tap","ضربه نرم","impact","wav"),
  StudioSound("sparkle","درخشش","bell","wav"),
  StudioSound("kenney_click_001","کلیک ۱","click","ogg"),
  StudioSound("kenney_click_003","کلیک ۲","click","ogg"),
  StudioSound("kenney_click_005","کلیک ۳","click","ogg"),
  StudioSound("kenney_tick_001","تیک ۱","click","ogg"),
  StudioSound("kenney_tick_002","تیک ۲","click","ogg"),
  StudioSound("kenney_toggle_002","کلید","click","ogg"),
  StudioSound("kenney_switch_002","سوئیچ ۱","click","ogg"),
  StudioSound("kenney_switch_005","سوئیچ ۲","click","ogg"),
  StudioSound("kenney_select_001","انتخاب ۱","pop","ogg"),
  StudioSound("kenney_select_004","انتخاب ۲","pop","ogg"),
  StudioSound("kenney_select_007","انتخاب ۳","pop","ogg"),
  StudioSound("kenney_confirmation_001","تأیید ۱","bell","ogg"),
  StudioSound("kenney_confirmation_002","تأیید ۲","bell","ogg"),
  StudioSound("kenney_confirmation_004","تأیید ۳","bell","ogg"),
  StudioSound("kenney_question_001","پرسش ۱","bell","ogg"),
  StudioSound("kenney_question_003","پرسش ۲","bell","ogg"),
  StudioSound("kenney_glass_001","شیشه ۱","bell","ogg"),
  StudioSound("kenney_glass_004","شیشه ۲","bell","ogg"),
  StudioSound("kenney_pluck_001","پلاک ۱","pop","ogg"),
  StudioSound("kenney_pluck_002","پلاک ۲","pop","ogg"),
  StudioSound("kenney_drop_001","افتادن ۱","impact","ogg"),
  StudioSound("kenney_drop_003","افتادن ۲","impact","ogg"),
  StudioSound("kenney_bong_001","ضربه بونگ","impact","ogg"),
  StudioSound("kenney_open_002","باز شدن","motion","ogg"),
];
const soundCategories={'all':'همه','pop':'پاپ و اعلان','click':'کلیک و تایپ','bell':'زنگ و تأیید','motion':'حرکت و انتقال','impact':'ضربه'};
final soundLabels=Map<String,String>.unmodifiable({for(final e in studioSounds)e.id:e.name});
final revealSoundIds=List<String>.unmodifiable(studioSounds.map((e)=>e.id));
StudioSound studioSound(String id)=>studioSounds.firstWhere((e)=>e.id==id,orElse:()=>studioSounds.first);
