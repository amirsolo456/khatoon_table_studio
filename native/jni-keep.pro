# Java/Kotlin methods accessed dynamically by the bundled native engines.
-keep class ai.onnxruntime.** { *; }
-keep class com.write4me.llama_flutter_android.** { *; }
-keep class kotlin.jvm.functions.** { *; }
-keep class * implements kotlin.jvm.functions.Function1 { *; }
