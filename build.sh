#!/bin/bash
# Сборка без Gradle и сторонних библиотек: нужен только Android SDK и JDK 17.
set -euo pipefail
P=$(ls -d "$ANDROID_HOME"/platforms/android-3[4-9]* | sort -V | tail -1)/android.jar
B=$(ls -d "$ANDROID_HOME"/build-tools/3[4-9].* | sort -V | tail -1); echo "$P $B"
KEY=${KEY:-$HOME/.sign/key.jks}; mkdir -p "$(dirname "$KEY")" out
[ -f "$KEY" ] || keytool -genkeypair -keystore "$KEY" -storepass android -alias app -keyalg RSA -keysize 2048 -validity 10000 -dname "CN=Shop Helper"
make() { # папка, имя, пакет ресурсов, id приложения
  local s=$1/src/main o=out/$2; rm -rf "$o"; mkdir -p "$o/gen" "$o/cls" "$o/dex"
  [ -d "$s/res" ] && "$B/aapt2" compile --dir "$s/res" -o "$o/res.zip"
  local a=(); [ -f "$o/res.zip" ] && a+=("$o/res.zip"); [ -d "$s/assets" ] && a+=(-A "$s/assets")
  "$B/aapt2" link -o "$o/a.apk" -I "$P" --manifest "$s/AndroidManifest.xml" --java "$o/gen" --custom-package "$3" --rename-manifest-package "$4" \
    --min-sdk-version 26 --target-sdk-version 34 --version-code "${GITHUB_RUN_NUMBER:-1}" --version-name "1.${GITHUB_RUN_NUMBER:-0}" "${a[@]}"
  javac -encoding UTF-8 -source 17 -target 17 -Xlint:-options -cp "$P" -d "$o/cls" $(find "$s/java" "$o/gen" -name '*.java')
  "$B/d8" --release --min-api 26 --lib "$P" --output "$o/dex" $(find "$o/cls" -name '*.class')
  (cd "$o/dex" && zip -q ../a.apk classes.dex)
  "$B/zipalign" -f 4 "$o/a.apk" "$o/b.apk"
  "$B/apksigner" sign --ks "$KEY" --ks-pass pass:android --out "out/$2.apk" "$o/b.apk"
  "$B/apksigner" verify "out/$2.apk"; ls -la "out/$2.apk"
}
make app shop-helper kz.shophelper kz.shophelper
make fake fake kz.fakeshop com.xunmeng.pinduoduo
