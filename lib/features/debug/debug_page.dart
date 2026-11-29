import 'package:flutter/material.dart';

import '../../api_lab.dart';
import '../../web_lab.dart';

/// 开发调试台（S0 的探针保留下来当工具用）。
class DebugPage extends StatelessWidget {
  const DebugPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('调试台')),
      body: ListView(
        children: [
          ListTile(
            leading: const Icon(Icons.language),
            title: const Text('登录探针'),
            subtitle: const Text('打开平台登录页，读 Cookie 与 localStorage'),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute<void>(builder: (_) => const WebLabPage()),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.api),
            title: const Text('接口探针'),
            subtitle: const Text('填 URL / Header，直接看状态码与 JSON'),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute<void>(builder: (_) => const ApiLabPage()),
            ),
          ),
        ],
      ),
    );
  }
}