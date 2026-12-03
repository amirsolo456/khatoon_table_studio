package ir.khatoon.khatoon_table_studio;

import android.content.res.AssetManager;
import android.graphics.Typeface;
import java.util.*;

final class PersianFonts {
 static final Set<String> ALL=new HashSet<>(Arrays.asList("vazirmatn","estedad","sahel","shabnam","samim","parastoo","gandom","tanha","nahid","lalezar","jomhuria","markazitext","amiri","notonaskharabic","notosansarabic","notokufiarabic","notonastaliqurdu","reemkufi","rakkas"));
 static final Set<String> VARIABLE=new HashSet<>(Arrays.asList("vazirmatn","estedad","sahel","markazitext","notonaskharabic","notosansarabic","notokufiarabic","notonastaliqurdu","reemkufi"));
 static final Set<String> BOLD=new HashSet<>(Arrays.asList("shabnam","samim","parastoo","amiri"));
 private static final Map<String,Typeface> cache=new HashMap<>();
 private static AssetManager assets;
 static synchronized void init(AssetManager a){assets=a;cache.clear();}
 static boolean valid(String name){return name!=null&&ALL.contains(name);}
 static String safe(String name){return valid(name)?name:"vazirmatn";}
 static synchronized Typeface get(String name,boolean bold){
  name=safe(name);String key=name+":"+bold;
  Typeface cached=cache.get(key);if(cached!=null)return cached;
  if(assets==null)throw new IllegalStateException("Persian font assets not initialized");
  String path="flutter_assets/assets/fonts/"+name+(bold&&BOLD.contains(name)?"-bold":"")+".ttf";
  Typeface font;
  try{
   if(VARIABLE.contains(name)){
    font=new Typeface.Builder(assets,path).setFontVariationSettings("'wght' "+(bold?700:400)).build();
   }else{
    font=Typeface.createFromAsset(assets,path);
    if(bold&&!BOLD.contains(name))font=Typeface.create(font,Typeface.BOLD);
   }
   if(font==null)throw new IllegalStateException("Font failed to load: "+name);
  }catch(RuntimeException e){throw new IllegalStateException("Missing or unreadable bundled Persian font: "+name,e);}
  cache.put(key,font);return font;
 }
}
