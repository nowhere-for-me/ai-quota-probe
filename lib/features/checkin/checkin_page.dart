import 'package:flutter/material.dart';

/// 签到页：S1 阶段是占位，引擎在 S12。
class CheckinPage extends StatelessWidget {
  const CheckinPage({super.key});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('签到')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.verified_outlined, size: 56, color: t.colorScheme.outline),
              const SizedBox(height: 16),
              Text('还没有可签到的平台', style: t.textTheme.titleMedium),
              const SizedBox(height: 8),
              Text(
                '添加支持签到的平台后，这里会出现每家的领取按钮。',
                textAlign: TextAlign.center,
                style: t.textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
    );
  }
}