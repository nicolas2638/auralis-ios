#!/usr/bin/env bash
# Build the isolated Android test harness from the shipping lyrics class.
set -euo pipefail
export LC_ALL=C.UTF-8
B=$(find "$ANDROID_HOME/build-tools" -mindepth 1 -maxdepth 1 -type d | grep -E '/[0-9]+\.[0-9]+\.[0-9]+$' | sort -V | tail -1)
A=$(find "$ANDROID_HOME/platforms" -name android.jar | grep -E '/android-[0-9]+/android.jar$' | sort -V | tail -1)
export PATH="$B:$PATH"
mkdir -p tmp/check/{classes,dex}
cat >tmp/check/AndroidManifest.xml <<'XML'
<manifest xmlns:android="http://schemas.android.com/apk/res/android" package="be.auralis.lyricstest">
 <uses-sdk android:minSdkVersion="26" android:targetSdkVersion="34"/>
 <uses-permission android:name="android.permission.INTERNET"/>
 <application android:allowBackup="false" android:label="Auralis Test"/>
 <instrumentation android:name="be.auralis.music.LyricsTest" android:targetPackage="be.auralis.lyricstest"/>
</manifest>
XML
aapt2 link -I "$A" -o tmp/check/base.apk --manifest tmp/check/AndroidManifest.xml
javac -encoding UTF-8 --release 8 -classpath "$A" -d tmp/check/classes Android/LyricsCache.java DeviceCheck/LyricsTest.java
d8 --lib "$A" --min-api 26 --output tmp/check/dex tmp/check/classes/be/auralis/music/*.class
(cd tmp/check/dex && zip -q ../base.apk classes*.dex)
zipalign -f -p 4 tmp/check/base.apk tmp/check/aligned.apk
PASS=$(openssl rand -hex 25)
export PASS
keytool -genkeypair -storetype PKCS12 -keyalg RSA -keysize 2048 -dname "CN=Auralis Isolated Test" -alias local -keystore tmp/check/key.p12 -storepass:env PASS -validity 2
apksigner sign --ks tmp/check/key.p12 --ks-pass env:PASS --out tmp/check/test.apk tmp/check/aligned.apk
rm tmp/check/key.p12
adb install tmp/check/test.apk
for mode in first replay; do
  adb shell am force-stop be.auralis.lyricstest
  if [[ "$mode" == 'replay' ]]; then
    adb shell svc wifi disable
    adb shell svc data disable
  fi
  timeout 65 adb shell am instrument -w -e mode "$mode" be.auralis.lyricstest/be.auralis.music.LyricsTest | tee tmp/check/result.log
  grep -q 'result=PASS' tmp/check/result.log
done
adb uninstall be.auralis.lyricstest
