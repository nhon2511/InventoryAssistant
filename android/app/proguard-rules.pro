# ML Kit discovers these manifest registrars through a reflective no-arg call.
-keepclassmembers class com.google.mlkit.** implements com.google.firebase.components.ComponentRegistrar {
    public <init>();
}
