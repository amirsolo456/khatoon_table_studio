import 'package:flutter/material.dart';

class TableColorResult{
  final int? color;
  const TableColorResult(this.color);
}

/// RGB stays opaque; table transparency is controlled separately.
class TableColorPicker extends StatefulWidget{
  final bool lines;
  final int? initial;
  final int preset;
  final ValueChanged<int?> preview;
  const TableColorPicker({super.key,required this.lines,required this.initial,required this.preset,required this.preview});
  @override State<TableColorPicker> createState()=>_TableColorPickerState();
}
class _TableColorPickerState extends State<TableColorPicker>{
  static const palette=<int>[
    0xff000000,0xffffffff,0xffeeeeee,0xffb0bec5,0xff616161,0xff263238,
    0xff0e2329,0xff245359,0xff00897b,0xff00bcd4,0xff1565c0,0xff3949ab,
    0xff7b1fa2,0xffec407a,0xffd32f2f,0xffef6c00,0xffffd66a,0xffffeb3b,
    0xff388e3c,0xff8bc34a,0xff795548,0xffd7ccc8,0xfff5f6f7,0xff659a9e,
  ];
  late int? chosen=widget.initial;
  int get value=>chosen??widget.preset;
  late final TextEditingController hex=TextEditingController(text:format(value));
  String? invalid;
  String format(int v)=>(v&0xffffff).toRadixString(16).padLeft(6,'0').toUpperCase();
  @override void dispose(){hex.dispose();super.dispose();}
  void change(int? next,{bool syncHex=true}){
    setState((){chosen=next;invalid=null;if(syncHex)hex.text=format(value);});
    widget.preview(next);
  }
  void typeHex(String raw){
    var s=raw.trim();
    if(s.startsWith('#'))s=s.substring(1);
    final n=s.length==6?int.tryParse(s,radix:16):null;
    if(n==null||n<0||n>0xffffff){setState(()=>invalid='کد شش رقمی RGB وارد کنید');return;}
    change(0xff000000|n,syncHex:false);
  }
  Widget channel(String name,int shift,Color tint){
    final v=(value>>shift)&255;
    return Row(children:[
      SizedBox(width:42,child:Text(name)),
      Expanded(child:Slider(min:0,max:255,divisions:255,activeColor:tint,value:v.toDouble(),onChanged:(n)=>change((value&~(255<<shift))|(n.round()<<shift)))),
      SizedBox(width:30,child:Text('$v',textAlign:TextAlign.center)),
    ]);
  }
  @override Widget build(BuildContext context){
    final keyboard=MediaQuery.viewInsetsOf(context).bottom;
    final theme=Theme.of(context);
    return Padding(padding:EdgeInsets.only(bottom:keyboard),child:FractionallySizedBox(heightFactor: keyboard > 0 ? 0.95 : 0.60,child:Column(children:[
      Padding(padding:const EdgeInsets.fromLTRB(16,6,8,2),child:Row(children:[
        Expanded(child:Text(widget.lines?'رنگ خطوط جدول':'رنگ پس‌زمینه جدول',style:theme.textTheme.titleLarge)),
        IconButton(tooltip:'لغو',onPressed:()=>Navigator.pop(context),icon:const Icon(Icons.close)),
      ])),
      Expanded(child:ListView(padding:const EdgeInsets.symmetric(horizontal:16),children:[
        Text(widget.lines?'رنگ خطوط داخلی و کادر واقعی جدول. کادر زرد راهنما فقط برای تدوین است.':'رنگ زمینه و سرستون؛ شفافیت در ابزار جداگانه تنظیم می‌شود.'),
        const SizedBox(height:8),
        Container(height:42,decoration:BoxDecoration(color:Color(value),border:Border.all(color:theme.colorScheme.outline),borderRadius:BorderRadius.circular(8))),
        const SizedBox(height:8),
        Wrap(spacing:6,runSpacing:6,children:[
          for(final color in palette)Semantics(label:'رنگ #${format(color)}',selected:value==color,button:true,child:InkWell(borderRadius:BorderRadius.circular(22),onTap:()=>change(color),child:Container(
            width:42,height:42,decoration:BoxDecoration(color:Color(color),shape:BoxShape.circle,border:Border.all(color:value==color?theme.colorScheme.primary:theme.colorScheme.outline,width:value==color?3:1)),
            child:value==color?Icon(Icons.check,color:Color(color).computeLuminance()>.45?Colors.black:Colors.white):null,
          ))),
        ]),
        const SizedBox(height:8),
        channel('قرمز',16,Colors.red),channel('سبز',8,Colors.green),channel('آبی',0,Colors.blue),
        TextField(controller:hex,textDirection:TextDirection.ltr,maxLength:7,decoration:InputDecoration(labelText:'کد HEX',prefixText:'#',counterText:'',errorText:invalid),onChanged:typeHex),
        TextButton.icon(onPressed:()=>change(null),icon:const Icon(Icons.restart_alt),label:const Text('رنگ پیش‌فرض طرح')),
      ])),
      SafeArea(top:false,child:Padding(padding:const EdgeInsets.all(10),child:Row(children:[
        TextButton(onPressed:()=>Navigator.pop(context),child:const Text('لغو')),
        Expanded(child:FilledButton(onPressed:invalid==null?()=>Navigator.pop(context,TableColorResult(chosen)):null,child:const Text('اعمال رنگ'))),
      ]))),
    ])));
  }
}
