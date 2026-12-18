import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

class AuthPage extends StatefulWidget {
  const AuthPage({super.key});
  @override
  State<AuthPage> createState() => _AuthPageState();
}

class _AuthPageState extends State<AuthPage> {
  final form = GlobalKey<FormState>();
  final email = TextEditingController();
  final password = TextEditingController();
  final name = TextEditingController();
  bool isSignUp = false;
  bool loading = false;

  @override
  void dispose() {
    email.dispose();
    password.dispose();
    name.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    if (!form.currentState!.validate()) return;
    setState(() => loading = true);
    final auth = FirebaseAuth.instance;
    final id = email.text.trim();
    final userName = name.text.trim();
    try {
      if (isSignUp) {
        final cred = await auth.createUserWithEmailAndPassword(
          email: id,
          password: password.text,
        );
        await FirebaseFirestore.instance
            .collection('users')
            .doc(cred.user!.uid)
            .set({
          'email': id,
          'name': userName,
          'createdAt': FieldValue.serverTimestamp(),
        });
      } else {
        await auth.signInWithEmailAndPassword(
          email: id,
          password: password.text,
        );
      }
    } on FirebaseAuthException catch (e) {
      showError(switch (e.code) {
        'email-already-in-use' => '이미 가입된 이메일입니다.',
        'invalid-email' => '이메일 형식이 올바르지 않습니다.',
        'weak-password' => '비밀번호는 6자 이상이어야 합니다.',
        'invalid-credential' ||
        'wrong-password' ||
        'user-not-found' =>
          '이메일 또는 비밀번호가 틀렸습니다.',
        _ => '오류: ${e.code}',
      });
    } catch (e) {
      showError('오류: $e');
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  void showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  InputDecoration field(String label, IconData icon) => InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFE6F2F1),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Container(
            constraints: const BoxConstraints(maxWidth: 420),
            padding: const EdgeInsets.all(32),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(24),
            ),
            child: Form(
              key: form,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Icon(Icons.air, size: 56, color: Colors.teal),
                  const SizedBox(height: 12),
                  const Text('우리 동네 대기질',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          fontSize: 26, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 6),
                  const Text('실시간 대기질과 생활 가이드를 확인하세요',
                      textAlign: TextAlign.center),
                  const SizedBox(height: 28),
                  TextFormField(
                    controller: email,
                    keyboardType: TextInputType.emailAddress,
                    decoration: field('아이디(이메일)', Icons.mail_outline),
                    validator: (v) =>
                        RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$')
                                .hasMatch((v ?? '').trim())
                            ? null
                            : '이메일 형식으로 입력하세요.',
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: password,
                    obscureText: true,
                    decoration: field('비밀번호', Icons.lock_outline),
                    validator: (v) =>
                        (v ?? '').length >= 6 ? null : '6자 이상 입력하세요.',
                  ),
                  if (isSignUp) ...[
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: name,
                      decoration: field('이름', Icons.person_outline),
                      validator: (v) =>
                          (v ?? '').trim().isNotEmpty ? null : '이름을 입력하세요.',
                    ),
                  ],
                  const SizedBox(height: 24),
                  FilledButton(
                    onPressed: loading ? null : submit,
                    style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(52)),
                    child: Text(
                        loading ? '처리 중...' : (isSignUp ? '회원가입' : '로그인'),
                        style: const TextStyle(fontSize: 16)),
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: loading
                        ? null
                        : () => setState(() => isSignUp = !isSignUp),
                    child: Text(isSignUp
                        ? '이미 계정이 있나요? 로그인'
                        : '계정이 없나요? 회원가입'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}