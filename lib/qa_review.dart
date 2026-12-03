import 'package:flutter/material.dart';
import 'offline_qa.dart';

class QaReviewPage extends StatefulWidget {
  final QaAnalysis result;
  final double duration;
  final Future<void> Function(double,double) listen;
  const QaReviewPage({super.key,required this.result,required this.duration,required this.listen});
  @override State<QaReviewPage> createState()=>_QaReviewPageState();
}
class _QaReviewPageState extends State<QaReviewPage>{
  late final List<QaPair> pairs;
  final Set<QaPair> selected={};
  bool listening=false;
  @override void initState(){super.initState();pairs=[...widget.result.pairs];selected.addAll(pairs.take(5));}
  Future<void> play(double a,double b)async{
    if(!a.isFinite||!b.isFinite||a<0||b<=a||b>widget.duration){message('بازه پخش نامعتبر است');return;}
    setState(()=>listening=true);
    try{await widget.listen(a,b);}catch(e){if(mounted)message('$e');}
    finally{if(mounted)setState(()=>listening=false);}
  }
  void message(String text)=>ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(text)));
  Widget words(String label,String initial,ValueChanged<String> change)=>TextFormField(initialValue:initial,maxLines:2,onChanged:change,decoration:InputDecoration(labelText:label));
  Widget seconds(String label,double initial,ValueChanged<double> change)=>TextFormField(initialValue:initial.toStringAsFixed(3),textDirection:TextDirection.ltr,keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:InputDecoration(labelText:label),onChanged:(v){
    const fa='۰۱۲۳۴۵۶۷۸۹',ar='٠١٢٣٤٥٦٧٨٩';
    for(var i=0;i<10;i++){v=v.replaceAll(fa[i],'$i').replaceAll(ar[i],'$i');}
    change(double.tryParse(v.replaceAll('٫','.'))??double.nan);
  });
  void addPair(){
    final p=QaPair('','','','',0,widget.duration/2,widget.duration/2,widget.duration,0,widget.duration/2);
    setState((){pairs.add(p);if(selected.length<5)selected.add(p);});
  }
  void apply(){
    final p=pairs.where(selected.contains).toList();
    if(p.isEmpty||p.length>5||p.any((v)=>!v.valid(widget.duration))){message('یک تا پنج جفت را با متن و زمان معتبر انتخاب کنید.');return;}
    Navigator.pop(context,p);
  }
  @override Widget build(BuildContext context)=>Scaffold(
    appBar:AppBar(title:const Text('بازبینی سؤال و جواب')),
    body:ListView(padding:const EdgeInsets.all(12),children:[
      const Text('هر سؤال یک ستون و جواب آن یک سلول خواهد بود. متن تشخیص داده‌شده، متن نمایشی و زمان‌ها مستقل قابل اصلاح هستند. زمان‌ها تقریبی‌اند.'),
      if(widget.result.warning!=null)Text(widget.result.warning!),
      ExpansionTile(title:const Text('متن زمان‌دار فیلم'),children:[
        for(final s in widget.result.speech)ListTile(dense:true,title:SelectableText(s.text),subtitle:Text('${s.start.toStringAsFixed(3)} – ${s.end.toStringAsFixed(3)}'),trailing:IconButton(onPressed:listening?null:()=>play(s.start,s.end),icon:const Icon(Icons.play_arrow))),
      ]),
      for(final p in pairs)Card(key:ObjectKey(p),child:Padding(padding:const EdgeInsets.all(12),child:Column(children:[
        CheckboxListTile(value:selected.contains(p),title:const Text('استفاده از این سؤال و جواب'),onChanged:(v)=>setState((){if(v==true&&selected.length<5){selected.add(p);}else if(v==false){selected.remove(p);}})),
        words('سؤال تشخیص داده‌شده',p.question,(v)=>p.question=v),
        Row(children:[Expanded(child:seconds('شروع سؤال',p.qStart,(v)=>p.qStart=v)),Expanded(child:seconds('پایان سؤال',p.qEnd,(v)=>p.qEnd=v)),IconButton(onPressed:listening?null:()=>play(p.qStart,p.qEnd),icon:const Icon(Icons.play_arrow))]),
        words('متن سرستون',p.header,(v)=>p.header=v),
        seconds('زمان نمایش سرستون',p.qAt,(v)=>p.qAt=v),
        const Divider(),
        words('جواب تشخیص داده‌شده',p.answer,(v)=>p.answer=v),
        Row(children:[Expanded(child:seconds('شروع جواب',p.aStart,(v)=>p.aStart=v)),Expanded(child:seconds('پایان جواب',p.aEnd,(v)=>p.aEnd=v)),IconButton(onPressed:listening?null:()=>play(p.aStart,p.aEnd),icon:const Icon(Icons.play_arrow))]),
        words('متن داخل سلول',p.cell,(v)=>p.cell=v),
        seconds('زمان نمایش جواب',p.aAt,(v)=>p.aAt=v),
      ]))),
      OutlinedButton(onPressed:listening?null:addPair,child:const Text('افزودن سؤال و جواب دستی')),
    ]),
    bottomNavigationBar:SafeArea(child:Padding(padding:const EdgeInsets.all(8),child:FilledButton(onPressed:listening?null:apply,child:Text('ساخت جدول (${selected.length}/۵)')))),
  );
}
