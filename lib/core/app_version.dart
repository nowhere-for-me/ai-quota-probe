/// 当前版本号。
///
/// **改版本时必须同时改 pubspec.yaml**，`test/update_check_test.dart` 会校验两者一致，
/// 避免「检查更新」拿旧版本号去比，永远提示有新版本。
const appVersion = '0.6.8';
