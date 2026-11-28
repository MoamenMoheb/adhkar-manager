import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../services/supabase_service.dart';
import '../core/constants/constants.dart';
import '../core/utils/app_locale.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final SupabaseService _service = SupabaseService.instance;
  bool _isSignUp = false;
  String _gender = 'male';
  String _avatarId = 'm1';

  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _nameController = TextEditingController();
  bool _loading = false;
  String? _error;

  Future<void> _submit() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      if (_isSignUp) {
        final res = await _service.signUp(
          email: _emailController.text.trim(),
          password: _passwordController.text.trim(),
          displayName: _nameController.text.trim(),
          gender: _gender,
          avatarId: _gender == 'female' ? 'f1' : 'm1',
        );
        if (res.session == null) {
          if (!mounted) return;
          final tr = AppLocale.instance.tr;
          await showDialog(
            context: context,
            builder: (ctx) => AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              title: Row(
                children: [
                  const Icon(Icons.mark_email_read, color: AppConstants.tertiary),
                  const SizedBox(width: 8),
                  Text(tr('تأكيد البريد الإلكتروني', 'Confirm Email'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                ],
              ),
              content: Text(
                tr(
                  'تم إرسال رابط تأكيد الحساب إلى:\n${_emailController.text.trim()}\n\nيرجى فتح بريدك والضغط على رابط التفعيل، ثم العودة لتسجيل الدخول.',
                  'A confirmation link has been sent to:\n${_emailController.text.trim()}\n\nPlease open your email, tap the activation link, then return to sign in.',
                ),
                style: const TextStyle(fontSize: 13, height: 1.5),
              ),
              actions: [
                ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: AppConstants.primary),
                  onPressed: () {
                    Navigator.pop(ctx);
                    setState(() => _isSignUp = false);
                  },
                  child: Text(tr('حسناً، الانتقال لتسجيل الدخول', 'OK, Go to Sign In'), style: const TextStyle(color: Colors.white)),
                ),
              ],
            ),
          );
          return;
        }
      } else {
        await _service.signIn(
          email: _emailController.text.trim(),
          password: _passwordController.text.trim(),
        );
      }
      if (mounted) Navigator.pop(context);
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tr = AppLocale.instance.tr;
    return Scaffold(
      appBar: AppBar(title: Text(_isSignUp ? tr('إنشاء حساب جديد', 'Create Account') : tr('تسجيل الدخول', 'Sign In'), style: GoogleFonts.ibmPlexSansArabic())),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            // App Islamic Icon
            Container(
              width: 84,
              height: 84,
              margin: const EdgeInsets.only(bottom: 16),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(22),
                boxShadow: [
                  BoxShadow(
                    color: AppConstants.primary.withOpacity(0.3),
                    blurRadius: 16,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(22),
                child: Image.asset('assets/icons/app_icon.png', fit: BoxFit.cover),
              ),
            ),
            Text(
              tr('روضة الأذكار', 'Adhkar Sanctuary'),
              style: GoogleFonts.ibmPlexSansArabic(fontSize: 18, fontWeight: FontWeight.bold, color: AppConstants.textPrimary(context)),
            ),
            const SizedBox(height: 20),
            if (_error != null) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: Colors.red.withOpacity(0.1), borderRadius: BorderRadius.circular(12)),
                child: Text(_error!, style: const TextStyle(color: Colors.red, fontSize: 12)),
              ),
              const SizedBox(height: 16),
            ],
            if (_isSignUp) ...[
              TextField(
                controller: _nameController,
                decoration: InputDecoration(labelText: tr('الاسم المعروض للأصدقاء', 'Display Name'), prefixIcon: const Icon(Icons.person)),
              ),
              const SizedBox(height: 16),
              // Gender selection (Crucial for separated male/female dashboards!)
              Row(
                children: [
                  Text(tr('الجنس:', 'Gender:'), style: const TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(width: 16),
                  ChoiceChip(
                    label: Text(tr('رجل', 'Male')),
                    selected: _gender == 'male',
                    selectedColor: AppConstants.accentBg(context),
                    labelStyle: TextStyle(color: _gender == 'male' ? Colors.white : AppConstants.textSecondary(context)),
                    onSelected: (_) => setState(() => _gender = 'male'),
                  ),
                  const SizedBox(width: 8),
                  ChoiceChip(
                    label: Text(tr('امرأة', 'Female')),
                    selected: _gender == 'female',
                    selectedColor: AppConstants.accentBg(context),
                    labelStyle: TextStyle(color: _gender == 'female' ? Colors.white : AppConstants.textSecondary(context)),
                    onSelected: (_) => setState(() => _gender = 'female'),
                  ),
                ],
              ),
              const SizedBox(height: 16),
            ],
            TextField(
              controller: _emailController,
              decoration: InputDecoration(labelText: tr('البريد الإلكتروني', 'Email'), prefixIcon: const Icon(Icons.email)),
              keyboardType: TextInputType.emailAddress,
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _passwordController,
              decoration: InputDecoration(labelText: tr('كلمة المرور', 'Password'), prefixIcon: const Icon(Icons.lock)),
              obscureText: true,
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: AppConstants.accentBg(context), foregroundColor: Colors.white),
                onPressed: _loading ? null : _submit,
                child: _loading
                    ? const CircularProgressIndicator(color: Colors.white)
                    : Text(_isSignUp ? tr('إنشاء حساب والبدء في التنافس', 'Create Account') : tr('تسجيل الدخول', 'Sign In'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
              ),
            ),
            const SizedBox(height: 16),
            TextButton(
              onPressed: () => setState(() => _isSignUp = !_isSignUp),
              child: Text(_isSignUp ? tr('لديك حساب بالفعل؟ سجل دخولك', 'Already have an account? Sign in') : tr('ليس لديك حساب؟ أنشئ حساباً جديداً', "Don't have an account? Sign up")),
            ),
          ],
        ),
      ),
    );
  }
}
