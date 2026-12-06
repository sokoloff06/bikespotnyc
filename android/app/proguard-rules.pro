# Keep fields of Protobuf GeneratedMessageLite classes accessed via reflection
# by com.google.protobuf.MessageSchema (fixes Firebase Performance AppStartTrace
# NoSuchFieldException: No field name_ under R8 full mode / AGP 9).
-keepclassmembers class * extends com.google.protobuf.GeneratedMessageLite {
    <fields>;
}
