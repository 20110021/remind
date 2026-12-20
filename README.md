# 提醒

轻量的本地提醒 App，支持 Android 与 Windows。

- 标题 + 时间 + 重复（不重复 / 每天 / 每周 / 每月）
- 到点系统通知，App 关闭时也会提醒；通知上可「完成」或「10 分钟后」
- 数据只存本机（应用数据目录下的 `reminders.json`），无账号、无同步

## 下载

推送 `v*` 标签后，GitHub Actions 会在 Releases 中附上 `remind-android.apk` 与 `remind-windows.zip`。每次推送到 main 的构建产物也可在 Actions 页面下载。

## 开发

```bash
flutter pub get
flutter test
flutter run
```

### 实现说明

- 通知：[flutter_local_notifications](https://pub.dev/packages/flutter_local_notifications)
  - Android 用精确闹钟（`USE_EXACT_ALARM`），重复提醒交给系统按日 / 周 / 月匹配，重启后由插件恢复
  - Windows 没有重复调度，提前排入接下来 24 次计划通知，每次启动 App 时补齐
- 每条提醒占用一段通知 id：`id * 64 + 0..23` 为各次提醒，`id * 64 + 63` 为稍后提醒

## 协议

MIT
