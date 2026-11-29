import 'models.dart';
import 'runner.dart';

/// 全局串行队列：一次只跑一个平台，避免同 IP 并发触发风控。
class CheckinQueue {
  CheckinQueue(this.runner);

  final CheckinRunner runner;
  bool _cancelled = false;

  bool get cancelled => _cancelled;

  void cancel() => _cancelled = true;

  /// 开始新一批之前显式复位；取消是粘性的，不会被 runAll 悄悄清掉。
  void reset() => _cancelled = false;

  /// 依次执行；取消后剩余任务标记为 cancelled（不跳过记录，用户要看到）。
  Future<List<CheckinResult>> runAll(
    List<CheckinTask> tasks, {
    void Function(int index, CheckinResult result)? onProgress,
  }) async {
    final results = <CheckinResult>[];
    for (var i = 0; i < tasks.length; i++) {
      if (_cancelled) {
        const r = CheckinResult(CheckinStatus.cancelled);
        results.add(r);
        onProgress?.call(i, r);
        continue;
      }
      final r = await runner.run(tasks[i], isCancelled: () => _cancelled);
      results.add(r);
      onProgress?.call(i, r);
    }
    return results;
  }
}