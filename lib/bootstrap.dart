import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:logger/logger.dart';
import 'package:smart_wms/core/network/client_endpoint.dart';
import 'package:smart_wms/core/network/nest_api_client.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Global logger instance.
final logger = Logger(
  printer: PrettyPrinter(methodCount: 0, printEmojis: false),
  level: kDebugMode ? Level.debug : Level.warning,
);

/// Bootstraps the application before `runApp`.
///
/// Initializes:
/// 1. Flutter binding
/// 2. Environment variables from `.env`
/// 3. Supabase SDK
/// 4. System UI overlays
Future<void> bootstrap() async {
  // 1. Ensure Flutter binding is initialized.
  WidgetsFlutterBinding.ensureInitialized();

  // 2. Load environment variables.
  await dotenv.load();

  // 3. Validate release targets before initializing Auth or restoring a session.
  final supabaseUrl = dotenv.env['SUPABASE_URL'] ?? '';
  if (!kDebugMode &&
      (parseClientEndpoint(supabaseUrl, requireHttps: true) == null ||
          parseClientEndpoint(
                NestApiClient.configuredBaseUrl,
                requireHttps: true,
              ) ==
              null)) {
    throw StateError('Bản phát hành cần địa chỉ HTTPS hợp lệ cho Auth và API.');
  }
  await Supabase.initialize(
    url: supabaseUrl,
    publishableKey: dotenv.env['SUPABASE_ANON_KEY'] ?? '',
    debug: kDebugMode,
  );

  logger.i('Supabase initialized successfully');

  // 4. Set preferred orientations for mobile.
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);
}
