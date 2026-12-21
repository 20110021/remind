# 提醒

轻量的本地提醒 App，适用于 Android 与 Windows。

- 标题、时间、重复（每天 / 每周 / 每月）
- 到点系统通知，App 关闭也会提醒，可直接「完成」或「10 分钟后」
- 数据只存本机，无需账号

## 下载

前往 [Releases](https://github.com/20110021/remind/releases/latest)：Android 安装 `remind-android.apk`，Windows 解压 `remind-windows.zip` 后运行 `remind.exe`。

## 开发

```bash
flutter pub get
flutter test
flutter run
```

推送 `v*` 标签即由 GitHub Actions 构建并发布。

通知基于 [flutter_local_notifications](https://pub.dev/packages/flutter_local_notifications)。Windows 不支持重复调度，每条重复提醒预先排入之后 24 次，启动 App 时补齐。

## 协议

[MIT](LICENSE)
