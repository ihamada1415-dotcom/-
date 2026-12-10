import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import 'components.dart';

class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        body: AppBackground(
          child: Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Text('📚', style: TextStyle(fontSize: 54)),
              const SizedBox(height: 12),
              Text('المكتبة', style: Theme.of(context).textTheme.headlineSmall),
              const SizedBox(height: 20),
              const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2.4, color: AppColors.amber),
              ),
            ]),
          ),
        ),
      );
}
