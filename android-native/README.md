# 爱查查 Android（Kotlin + Compose）

以 iOS 版 `native-ios/Sources` 为蓝本 1:1 移植，包名 `com.acc.tb`，与 iOS 同号（当前 1.0.0 / build 28 / versionCode 2704）。

```bash
bash scripts/build-apk.sh          # debug → out/ACC-1.0.0-build28-android.apk
bash scripts/build-apk.sh release  # release 未签名
```

移植计划与进度见 [docs/android-port.md](docs/android-port.md)。
