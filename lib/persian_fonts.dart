class PersianFont {
  final String id,name,category;
  final bool variable,hasBold;
  const PersianFont(this.id,this.name,this.category,this.variable,this.hasBold);
  String get asset=>'assets/fonts/$id.ttf';
}
const persianFonts=[
  PersianFont('vazirmatn','وزیرمتن','خوانا و مدرن',true,false),
  PersianFont('estedad','استعداد','مدرن و تیتر',true,false),
  PersianFont('sahel','ساحل','خوانا و ساده',true,false),
  PersianFont('shabnam','شبنم','نرم و خوانا',false,true),
  PersianFont('samim','صمیم','صمیمی و ساده',false,true),
  PersianFont('parastoo','پرستو','رسمی',false,true),
  PersianFont('gandom','گندم','رسمی',false,false),
  PersianFont('tanha','تنها','خوانا',false,false),
  PersianFont('nahid','ناهید','خوانا',false,false),
  PersianFont('lalezar','لاله‌زار','تیتر درشت',false,false),
  PersianFont('jomhuria','جمهوریا','تیتر فشرده',false,false),
  PersianFont('markazitext','مرکزی','رسمی و سنتی',true,false),
  PersianFont('amiri','امیری','نسخ و کلاسیک',false,true),
  PersianFont('notonaskharabic','نوتو نسخ','نسخ خوانا',true,false),
  PersianFont('notosansarabic','نوتو سنس','مدرن',true,false),
  PersianFont('notokufiarabic','نوتو کوفی','هندسی و کوفی',true,false),
  PersianFont('notonastaliqurdu','نوتو نستعلیق','خوشنویسی',true,false),
  PersianFont('reemkufi','ریم کوفی','کوفی',true,false),
  PersianFont('rakkas','رقاص','تزئینی',false,false),
];
const defaultPersianFont='vazirmatn';
PersianFont persianFont(String? id)=>persianFonts.firstWhere((f)=>f.id==id,orElse:()=>persianFonts.first);
bool validPersianFont(String? id)=>persianFonts.any((f)=>f.id==id);
