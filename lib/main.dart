import 'package:flutter/material.dart';

import 'app.dart';
import 'data/db.dart';
import 'data/repository.dart';
import 'data/secrets.dart';
import 'providers/registry.dart';
import 'state/app_state.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final db = await openAppDb();
  final state = AppState(
    repo: Repository(db),
    secrets: KeystoreSecretStore(),
    registry: buildDefaultRegistry(),
  );
  await state.load();
  await state.repo.pruneSnapshots(days: 30);
  runApp(AiQuotaApp(state: state));
}