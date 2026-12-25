import 'package:flutter/material.dart';
import '../../../services/localization_service.dart';
import '../tokens/colors.dart';

class SacredLoader extends StatelessWidget {
  final String? text;

  const SacredLoader({super.key, this.text});

  @override
  Widget build(BuildContext context) {
    final c = SacredColors.of(context);
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          CircularProgressIndicator(
            color: c.primaryAccent,
            strokeWidth: 2,
          ),
          if (text != null) ...[
            const SizedBox(height: 24),
            Text(
              text!,
              style: TextStyle(
                color: c.textSecondary,
                fontSize: 14,
                fontWeight: FontWeight.w500,
                letterSpacing:
                    LocalizationService.languageCode == 'en' ? 0.5 : 0,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ],
      ),
    );
  }
}
