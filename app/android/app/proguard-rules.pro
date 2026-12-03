# MediaPipe (MainActivity's Vision) sets its models up through protobuf-lite messages, which find their
# fields by name at run time: the release build's shrinker must not rename or drop them, or every model call
# fails with "Field platform_ for x1.F not found" and the cut-out quietly falls back to colours.
-keep class * extends com.google.protobuf.GeneratedMessageLite { *; }
-keep class com.google.mediapipe.** { *; }
# MediaPipe logs with Flogger, which finds its caller by its own class names on the stack: renamed, every
# model fails to start ("no caller found on the stack for: d1.d").
-keep class com.google.common.flogger.** { *; }

# Classes MediaPipe refers to but this app leaves out: LiteRT-LM (optional in its POM, used only by the
# image embedder), an AutoValue annotation and two graph-profiling protos.
-dontwarn com.google.ai.edge.litertlm.**
-dontwarn com.google.auto.value.extension.memoized.Memoized
-dontwarn com.google.mediapipe.proto.CalculatorProfileProto$CalculatorProfile
-dontwarn com.google.mediapipe.proto.GraphTemplateProto$CalculatorGraphTemplate
