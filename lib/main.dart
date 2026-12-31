import 'package:material_ui/material_ui.dart';

import 'media/video_backend.dart';
import 'screens/home_screen.dart';
import 'state/editor_controller.dart';
import 'theme/app_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // Windows needs its own video player plugin registered; web does nothing here.
  configureVideoBackend();
  runApp(const EditFastFreeApp());
}

class EditFastFreeApp extends StatefulWidget {
  const EditFastFreeApp({super.key});

  @override
  State<EditFastFreeApp> createState() => _EditFastFreeAppState();
}

class _EditFastFreeAppState extends State<EditFastFreeApp> {
  final EditorController _controller = EditorController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'قصة',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.darkTheme(),
      builder: (context, child) {
        return Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        );
      },
      home: HomeScreen(controller: _controller),
    );
  }
}
