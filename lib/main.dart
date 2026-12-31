import 'package:cupertino_ui/cupertino_ui.dart';

import 'screens/home_screen.dart';
import 'theme/ios_theme.dart';

void main() {
  runApp(const StructLabApp());
}

class StructLabApp extends StatefulWidget {
  const StructLabApp({super.key});

  @override
  State<StructLabApp> createState() => _StructLabAppState();
}

class _StructLabAppState extends State<StructLabApp> {
  bool _isDark = false;

  void _toggleTheme() {
    setState(() {
      _isDark = !_isDark;
      AppColors.setDark(_isDark);
    });
  }

  @override
  Widget build(BuildContext context) {
    AppColors.setDark(_isDark);
    return CupertinoApp(
      title: 'gravity — 2D Truss & Frame Analysis',
      debugShowCheckedModeBanner: false,
      theme: CupertinoThemeData(
        brightness: _isDark ? Brightness.dark : Brightness.light,
        primaryColor: AppColors.accent,
        scaffoldBackgroundColor: AppColors.canvasBg,
        barBackgroundColor: AppColors.cardBg,
        textTheme: CupertinoTextThemeData(
          primaryColor: AppColors.accent,
          textStyle: TextStyle(
            fontFamily: '.SF Pro Text',
            fontFamilyFallback: const [
              'Inter',
              'Helvetica Neue',
              'Roboto',
              'sans-serif',
            ],
            color: AppColors.ink,
          ),
        ),
      ),
      home: HomeScreen(
        isDark: _isDark,
        onToggleTheme: _toggleTheme,
      ),
    );
  }
}
