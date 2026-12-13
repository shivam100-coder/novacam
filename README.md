# NovaCam

Flutter camera for Android 10+ with a Java camera bridge and local processing. Use a physical phone with a current Android camera implementation. Designed for portrait orientation.

## Shoot
Allow Camera, choose Photo or Portrait, and tap the preview to focus on supported lenses. Capture, drag the circle over a subject and set its size. The area outside the feathered circle is softened on save. This is a radial effect, not segmentation. Auto color gently adjusts exposure, RGB balance and saturation. Disable both effects for the original camera JPEG. Processed images may be downsampled to fit device memory.

Video selects up to 1080p using device profiles, automatic white balance and stabilization where supported. Tap the microphone to switch to silent recording. Stop recording before leaving the app. Recordings end when the activity pauses. Preview and final framing can differ by device. Use the system Gallery for saved files in DCIM/NovaCam. The gallery shortcut opens the latest capture in the current session.

## Rebuild
Use Flutter 3.29.3, JDK 17, Android SDK 35, Gradle 8.10.2. From project root run the following using a standard Flutter installation. The wrapper JAR is generated locally.

    flutter pub get
    mkdir -p wrapper-init
    echo "rootProject.name='wrapper'" > wrapper-init/settings.gradle
    gradle -p wrapper-init wrapper --gradle-version 8.10.2
    cp -r wrapper-init/gradle wrapper-init/gradlew* android/
    flutter build apk --release --target-platform android-arm64

Local rebuilds use debug signing for testing. Configure a private release key before distributing. Test microphone denial, front and rear capture, background transitions and playback on hardware before deployment.
