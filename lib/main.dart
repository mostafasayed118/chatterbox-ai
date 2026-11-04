import 'package:chat_ai_app/app/shell/boot_loader.dart';
import 'package:flutter/material.dart';
import 'package:pdfrx/pdfrx.dart';

Future<void> main() async {
  // The first frame is a Flutter-owned loading screen: disk reads, the chat
  // decode isolate and the keychain migration all run inside [BootLoader], so
  // a failure there can show the retryable error screen instead of leaving the
  // native splash on screen forever.
  WidgetsFlutterBinding.ensureInitialized();
  // The document pipeline opens PDFs through the engine API before any pdfrx
  // widget exists, so the engine must be initialized here.
  await pdfrxFlutterInitialize();
  runApp(const BootLoader());
}
