import 'package:flutter/material.dart';
import 'package:nitnem/services/localization_service.dart';

class ManageNotificationsScreen extends StatelessWidget {
  const ManageNotificationsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tr('reminders.manage_title'))),
      body: Center(
        child: Text(tr('reminders.manage_body')),
      ),
    );
  }
}
