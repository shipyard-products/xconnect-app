# iPhone 真机 UI 自动测试常亮

设备首次解锁并信任开发电脑后，在仓库根目录为本次测试单独构建。指定真机标识后，下面的命令会覆盖安装当前工作区的 Release 测试包。

```bash
XCODE_XCCONFIG_FILE="$PWD/ios/Flutter/Automation.xcconfig" \
  flutter build ios --release --dart-define=XCONNECT_ACCOUNT_DELETION_ENABLED=true
xcrun devicectl device install app --device "${IOS_DEVICE:?请先指定真机 UDID}" build/ios/iphoneos/Runner.app
```

仅测试包在 XConnect 前台激活时禁用空闲计时器，失去焦点后恢复。手动锁屏、Apple 系统弹窗、Safari、设备管理策略不受此开关控制。跨应用测试请留意系统锁屏状态。无需修改用户的全局自动锁定设置。

结束后用普通 Release 包覆盖安装。不要将该变量导出到 shell 配置、CI、Archive 或上传流程。

```bash
flutter build ios --release --dart-define=XCONNECT_ACCOUNT_DELETION_ENABLED=true
xcrun devicectl device install app --device "${IOS_DEVICE:?请先指定真机 UDID}" build/ios/iphoneos/Runner.app
```
