#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
: "${ANDROID_JAR:?Set ANDROID_JAR to Android 35 android.jar}"
: "${KEYSTORE:?Set KEYSTORE to your own signing keystore path}"
: "${STOREPASS:?Set STOREPASS}"
mkdir -p out
rm -rf out/classes out/dex
mkdir out/classes out/dex
aapt2 compile --dir res -o out/resources.zip
aapt2 link -o out/base.apk -I "$ANDROID_JAR" --manifest AndroidManifest.xml -A assets out/resources.zip
if [ -n "${ECJ:-}" ]; then
 java -jar "$ECJ" -1.8 -proc:none -classpath "$ANDROID_JAR" -d out/classes src/*.java
else
 javac -source 8 -target 8 -classpath "$ANDROID_JAR" -d out/classes src/*.java
fi
d8 --min-api 26 --lib "$ANDROID_JAR" --output out/dex $(find out/classes -name '*.class')
zip -jq out/base.apk out/dex/classes.dex
zipalign -f 4 out/base.apk out/aligned.apk
apksigner sign --ks "$KEYSTORE" --ks-pass env:STOREPASS --out out/QuotaNest.apk out/aligned.apk
apksigner verify --verbose out/QuotaNest.apk
