import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'src/providers/bluetooth_provider.dart';
import 'src/screens/splash_screen.dart';
import 'src/interceptors/dio_client.dart';
import 'src/theme/app_theme.dart';
import 'src/theme/appearance_controller.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  DioClient.instance.initDio();
  runApp(const ArduinoBluetoothApp());
}

class ArduinoBluetoothApp extends StatelessWidget {
  const ArduinoBluetoothApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<BluetoothProvider>(
          create: (_) => BluetoothProvider(),
        ),
        ChangeNotifierProvider(create: (_) => AppearanceController()),
      ],
      child: Consumer<AppearanceController>(
        builder: (context, appearance, _) => MaterialApp(
          title: 'Arduino/Esp32 Controller',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          themeMode: appearance.mode,
          home: const SplashScreen(),
        ),
      ),
    );
  }
}
