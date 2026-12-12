import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'auth_screen.dart';
import 'profile_service.dart';

class AuthGate extends StatefulWidget {
  const AuthGate({super.key, required this.child});
  final Widget child;

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  String? preparedUserId;
  String? profileError;

  Future<void> prepareProfile(User user) async {
    if (preparedUserId == user.id) return;
    preparedUserId = user.id;
    try {
      await ProfileService.ensureOwnerProfile(user);
      if (mounted) setState(() => profileError = null);
    } catch (error) {
      preparedUserId = null;
      if (mounted) setState(() => profileError = error.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final client = Supabase.instance.client;
    return StreamBuilder<AuthState>(
      stream: client.auth.onAuthStateChange,
      initialData: AuthState(
        AuthChangeEvent.initialSession,
        client.auth.currentSession,
      ),
      builder: (context, snapshot) {
        final user = snapshot.data?.session?.user;
        if (user == null) return const AuthScreen();
        prepareProfile(user);
        if (profileError != null) {
          return Scaffold(
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('Your account is signed in, but the health profile could not be prepared.'),
                    const SizedBox(height: 12),
                    Text(profileError!, textAlign: TextAlign.center),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: () => setState(() { preparedUserId = null; profileError = null; }),
                      child: const Text('Try again'),
                    ),
                  ],
                ),
              ),
            ),
          );
        }
        return widget.child;
      },
    );
  }
}
