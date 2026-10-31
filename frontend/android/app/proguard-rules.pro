# Glance creates action callbacks by reflection. Its own rule keeps the classes, but R8's
# full mode still drops their unused constructors, so taps on the widget did nothing.
-keepclassmembers class * extends androidx.glance.appwidget.action.ActionCallback {
    <init>();
}
