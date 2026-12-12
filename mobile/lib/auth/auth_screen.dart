import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final email = TextEditingController();
  final password = TextEditingController();
  bool createAccount = false;
  bool busy = false;
  String? message;

  @override
  void dispose() {
    email.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    final emailValue = email.text.trim();
    final passwordValue = password.text;
    if (emailValue.isEmpty || !emailValue.contains('@') || passwordValue.length < 8) {
      setState(() => message = 'Enter a valid email and a password of at least 8 characters.');
      return;
    }
    setState(() { busy = true; message = null; });
    try {
      final auth = Supabase.instance.client.auth;
      if (createAccount) {
        final response = await auth.signUp(
          email: emailValue,
          password: passwordValue,
          data: {'display_name': 'Abba'},
        );
        if (response.session == null) {
          setState(() => message = 'Check your email to confirm your account, then sign in.');
        }
      } else {
        await auth.signInWithPassword(email: emailValue, password: passwordValue);
      }
    } on AuthException catch (error) {
      setState(() => message = error.message);
    } catch (_) {
      setState(() => message = 'We could not complete sign-in. Please try again.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text('vitalia', textAlign: TextAlign.center, style: TextStyle(fontSize: 38, fontWeight: FontWeight.w600, letterSpacing: -1)),
                  const SizedBox(height: 8),
                  Text(createAccount ? 'Create your private health account' : 'Welcome back', textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleLarge),
                  const SizedBox(height: 28),
                  TextField(controller: email, keyboardType: TextInputType.emailAddress, autofillHints: const [AutofillHints.email], decoration: const InputDecoration(labelText: 'Email')),
                  const SizedBox(height: 12),
                  TextField(controller: password, obscureText: true, autofillHints: [createAccount ? AutofillHints.newPassword : AutofillHints.password], decoration: const InputDecoration(labelText: 'Password')),
                  if (message != null) ...[
                    const SizedBox(height: 12),
                    Text(message!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                  ],
                  const SizedBox(height: 20),
                  FilledButton(onPressed: busy ? null : submit, child: Text(busy ? 'Please wait…' : createAccount ? 'Create account' : 'Sign in')),
                  TextButton(
                    onPressed: busy ? null : () => setState(() { createAccount = !createAccount; message = null; }),
                    child: Text(createAccount ? 'Already have an account? Sign in' : 'Create a new account'),
                  ),
                  const SizedBox(height: 12),
                  const Text('Your health information is private. Use your own account and never share your password.', textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: Colors.black54)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
