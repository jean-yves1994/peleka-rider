import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/peleka_button.dart';
import '../../../core/widgets/peleka_text_field.dart';
import 'auth_view_model.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});
  @override
  ConsumerState<LoginScreen> createState() => _S();
}

class _S extends ConsumerState<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _id = TextEditingController();
  final _pw = TextEditingController();
  bool _obscure = true;
  int _tab = 0; // 0 = email, 1 = phone

  @override
  void dispose() { _id.dispose(); _pw.dispose(); super.dispose(); }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final ok = await ref.read(authViewModelProvider.notifier).login(
      email: _tab == 0 ? _id.text.trim() : null,
      phone: _tab == 1 ? _id.text.trim() : null,
      password: _pw.text,
    );
    if (ok && mounted) context.go('/home');
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authViewModelProvider);
    return Scaffold(
      backgroundColor: AppColors.snow,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Form(
            key: _formKey,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const SizedBox(height: 20),
              Container(
                width: 56, height: 56,
                decoration: BoxDecoration(
                    color: AppColors.black, borderRadius: BorderRadius.circular(18)),
                child: const Icon(Icons.two_wheeler, color: Colors.white, size: 27)),
              const SizedBox(height: 22),
              const Text('Rider sign in', style: TextStyle(
                  fontSize: 27, fontWeight: FontWeight.w900, color: AppColors.charcoal)),
              const SizedBox(height: 6),
              const Text('Sign in to start receiving delivery jobs.',
                  style: TextStyle(fontSize: 14, color: AppColors.ash)),
              const SizedBox(height: 28),

              Container(
                decoration: BoxDecoration(
                    color: AppColors.cloud, borderRadius: BorderRadius.circular(14)),
                padding: const EdgeInsets.all(4),
                child: Row(children: [_tabBtn('Email', 0), _tabBtn('Phone', 1)])),
              const SizedBox(height: 20),

              PelekaTextField(
                label: _tab == 0 ? 'Email' : 'Phone number',
                hint: _tab == 0 ? 'you@peleka.rw' : '+2507XX XXX XXX',
                controller: _id,
                prefixIcon: _tab == 0 ? Icons.mail_outline : Icons.phone_outlined,
                keyboardType: _tab == 0 ? TextInputType.emailAddress : TextInputType.phone,
                validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null),
              const SizedBox(height: 16),
              PelekaTextField(
                label: 'Password',
                hint: 'Enter your password',
                controller: _pw,
                obscureText: _obscure,
                prefixIcon: Icons.lock_outline,
                suffix: IconButton(
                  icon: Icon(_obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                      size: 18, color: AppColors.silver),
                  onPressed: () => setState(() => _obscure = !_obscure)),
                validator: (v) => (v == null || v.isEmpty) ? 'Required' : null),

              if (auth.error != null) ...[
                const SizedBox(height: 14),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                      color: AppColors.errorBg, borderRadius: BorderRadius.circular(12)),
                  child: Row(children: [
                    const Icon(Icons.error_outline, color: AppColors.error, size: 16),
                    const SizedBox(width: 8),
                    Expanded(child: Text(auth.error!,
                        style: const TextStyle(color: AppColors.error, fontSize: 13))),
                  ])),
              ],

              const SizedBox(height: 24),
              PelekaButton(label: 'Sign in', loading: auth.loading, onPressed: _submit),
              const SizedBox(height: 24),

              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                    color: AppColors.cloud, borderRadius: BorderRadius.circular(14)),
                child: Row(children: const [
                  Icon(Icons.info_outline, size: 16, color: AppColors.ash),
                  SizedBox(width: 10),
                  Expanded(child: Text(
                      'Rider accounts are created by Peleka dispatch. Contact your '
                      'dispatcher if you need access.',
                      style: TextStyle(fontSize: 11.5, color: AppColors.graphite, height: 1.4))),
                ])),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _tabBtn(String label, int idx) {
    final sel = _tab == idx;
    return Expanded(child: GestureDetector(
      onTap: () => setState(() => _tab = idx),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: sel ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          boxShadow: sel
              ? [BoxShadow(color: Colors.black.withValues(alpha: 0.05),
                  blurRadius: 4, offset: const Offset(0, 1))]
              : null),
        child: Text(label, style: TextStyle(
            fontSize: 13, fontWeight: FontWeight.w600,
            color: sel ? AppColors.charcoal : AppColors.ash)))));
  }
}
