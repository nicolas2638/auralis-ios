#!/usr/bin/env bash
set -euo pipefail
export LC_ALL=C.UTF-8
B=$(find "$ANDROID_HOME/build-tools" -mindepth 1 -maxdepth 1 -type d | grep -E '/[0-9]+\.[0-9]+\.[0-9]+$' | sort -V | tail -1)
A=$(find "$ANDROID_HOME/platforms" -name android.jar | grep -E '/android-[0-9]+/android.jar$' | sort -V | tail -1)
export PATH="$B:$PATH"
mkdir -p tmp/{res/drawable-nodpi,assets,classes,dex}
cp Auralis/Assets.xcassets/AppIcon.appiconset/Auralis.png tmp/res/drawable-nodpi/icon.png
for mod in Automix Mixes Library; do cp "Auralis/$mod.txt" "tmp/assets/$mod.js"; done
{ printf 'const catalog='; cat Auralis/Catalog.json; printf ';\n'; } > tmp/assets/Catalog.js
cp Android/index.html tmp/assets/
node Checks/verify.mjs
node Android/test.mjs
aapt2 compile --dir tmp/res -o tmp/res.zip
aapt2 link -I "$A" -o tmp/base.apk --manifest Android/AndroidManifest.xml -A tmp/assets tmp/res.zip
javac -encoding UTF-8 -source 8 -target 8 -bootclasspath "$A" -d tmp/classes Android/*.java
d8 --lib "$A" --min-api 26 --output tmp/dex tmp/classes/be/auralis/music/*.class
(cd tmp/dex && zip -q ../base.apk classes*.dex)
zipalign -f -p 4 tmp/base.apk tmp/aligned.apk
PASS=$(openssl rand -hex 25)
export PASS
keytool -genkeypair -storetype PKCS12 -keyalg RSA -keysize 3072 -dname "CN=Auralis Android Test" -alias local -keystore tmp/test.p12 -storepass:env PASS -validity 3650
apksigner sign --ks tmp/test.p12 --ks-pass env:PASS --out Auralis-3.0-Android.apk tmp/aligned.apk
rm tmp/test.p12
apksigner verify --verbose --print-certs Auralis-3.0-Android.apk
aapt2 dump badging Auralis-3.0-Android.apk | head -15 || true
unzip -t Auralis-3.0-Android.apk
sha256sum Auralis-3.0-Android.apk
