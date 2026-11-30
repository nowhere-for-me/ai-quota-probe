import 'deepseek.dart';
import 'kimi.dart';
import 'openrouter.dart';
import 'quota_provider.dart';
import 'relay.dart';
import 'siliconflow.dart';
import 'qwen.dart';
import 'qwen_bailian.dart';
import 'workbuddy.dart';

/// 应用启动时注册所有已实现的平台。
ProviderRegistry buildDefaultRegistry() => ProviderRegistry([
      DeepSeekProvider(),
      KimiProvider(),
      SiliconFlowProvider(),
      OpenRouterProvider(),
      RelayProvider(),
      WorkBuddyProvider(),
      BailianBalanceProvider(),
      QwenProvider(),
    ]);

/// 已知但尚未接入的平台，用于「添加账号」时灰显。
const plannedProviders = <String, String>{
  'zhipu-cn': '智谱（国内）',
  'zhipu-global': '智谱（国际）',
  'claude': 'Claude',
};