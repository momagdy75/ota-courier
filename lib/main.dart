import 'package:flutter/material.dart';

import 'ui/update_screen.dart';

void main() => runApp(const OtaCourierApp());

class OtaCourierApp extends StatelessWidget {
  const OtaCourierApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'OTA Courier',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          fontFamily: 'Sora',
          scaffoldBackgroundColor: cream,
          colorScheme: ColorScheme.fromSeed(
              seedColor: orange, primary: orange, surface: cream, onSurface: coal),
        ),
        home: const UpdateScreen(),
      );
}
