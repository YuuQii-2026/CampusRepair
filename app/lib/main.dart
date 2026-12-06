import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'package:campus_repair/core/auth_state.dart';
import 'package:campus_repair/core/router.dart';
import 'package:campus_repair/core/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final auth = AuthState();
  await auth.init();
  runApp(CampusRepairApp(auth: auth));
}

class CampusRepairApp extends StatefulWidget {
  const CampusRepairApp({super.key, required this.auth});

  final AuthState auth;

  @override
  State<CampusRepairApp> createState() => _CampusRepairAppState();
}

class _CampusRepairAppState extends State<CampusRepairApp> {
  late final GoRouter _router = buildRouter(widget.auth);

  @override
  void dispose() {
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider<AuthState>.value(
      value: widget.auth,
      child: MaterialApp.router(
        title: '智慧校园报修',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        routerConfig: _router,
      ),
    );
  }
}
