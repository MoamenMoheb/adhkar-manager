import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:google_fonts/google_fonts.dart';
import '../core/constants/constants.dart';
import '../core/utils/app_locale.dart';
import '../services/supabase_service.dart';
import 'admin_dashboard_screen.dart';
import 'auth_screen.dart';
import 'friends_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final SupabaseService _service = SupabaseService.instance;
  bool _savingPrivacy = false;

  Future<void> _setPrivacy(String level) async {
    if (_savingPrivacy) return;
    setState(() => _savingPrivacy = true);
    try {
      await _service.updatePrivacyLevel(level);
      if (!mounted) return;
      final tr = AppLocale.instance.tr;
      final label = level == 'public'
          ? tr('عام (للجميع)', 'Public')
          : (level == 'friends' ? tr('أصدقائي فقط', 'Friends Only') : tr('خاص (مخفي)', 'Private'));
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('${tr("تم تحديث خصوصية النقاط إلى:", "Privacy updated to:")} $label')),
        );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('Error: $e')),
        );
    } finally {
      if (mounted) setState(() => _savingPrivacy = false);
    }
  }

  Widget _buildAvatarGrid({
    required List<Map<String, String>> avatars,
    required String currentAvatarId,
    required BuildContext sheetContext,
    required Color accentColor,
  }) {
    return GridView.builder(
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 5,
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
      ),
      itemCount: avatars.length,
      itemBuilder: (context, idx) {
        final av = avatars[idx];
        final isSelected = av['id'] == currentAvatarId;
        return InkWell(
          borderRadius: BorderRadius.circular(35),
          onTap: () async {
            final messenger = ScaffoldMessenger.of(this.context);
            final tr = AppLocale.instance.tr;
            Navigator.pop(sheetContext);
            try {
              await _service.updateAvatar(av['id']!);
              if (!mounted) return;
              setState(() {});
              messenger
                ..hideCurrentSnackBar()
                ..showSnackBar(
                  SnackBar(content: Text(tr('تم تحديث الصورة الرمزية', 'Avatar updated'))),
                );
            } catch (e) {
              if (!mounted) return;
              messenger
                ..hideCurrentSnackBar()
                ..showSnackBar(
                  SnackBar(content: Text('${tr("تعذر تحديث الصورة:", "Failed to update avatar:")} $e')),
                );
            }
          },
          child: Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: isSelected ? Border.all(color: accentColor, width: 2.5) : null,
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(35),
              child: Image.asset(av['asset']!, width: 70, height: 70, fit: BoxFit.cover),
            ),
          ),
        );
      },
    );
  }

  void _showAvatarPicker() {
    final currentAvatarId = _service.currentProfile?.avatarId ?? 'm1';
    final isDark = AppConstants.isDark(context);
    final accentColor = isDark ? const Color(0xFF10B981) : AppConstants.primary;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (sheetContext) {
        final tr = AppLocale.instance.tr;
        return Container(
          padding: const EdgeInsets.all(20),
          height: MediaQuery.of(sheetContext).size.height * 0.7,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      tr('اختر صورتك الرمزية (20 شخصية إسلامية)', 'Choose Your Avatar (20 Islamic Avatars)'),
                      style: GoogleFonts.ibmPlexSansArabic(fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(sheetContext),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Expanded(
                child: DefaultTabController(
                  length: 2,
                  child: Column(
                    children: [
                      TabBar(
                        tabs: [
                          Tab(text: tr('صور الرجال (10)', 'Men (10)')),
                          Tab(text: tr('صور النساء (10)', 'Women (10)')),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Expanded(
                        child: TabBarView(
                          children: [
                            _buildAvatarGrid(
                              avatars: AppConstants.maleAvatars,
                              currentAvatarId: currentAvatarId,
                              sheetContext: sheetContext,
                              accentColor: accentColor,
                            ),
                            _buildAvatarGrid(
                              avatars: AppConstants.femaleAvatars,
                              currentAvatarId: currentAvatarId,
                              sheetContext: sheetContext,
                              accentColor: accentColor,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final profile = _service.currentProfile;
    final user = _service.currentUser;
    final tr = AppLocale.instance.tr;

    if (user == null) {
      return Scaffold(
        appBar: AppBar(title: Text(tr('حسابي', 'My Account'))),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.account_circle, size: 80, color: Colors.grey),
                const SizedBox(height: 16),
                Text(
                  tr('سجل دخولك لحفظ نقاطك والتنافس مع أصدقائك', 'Sign in to save your points and compete with friends'),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),
                ElevatedButton(
                  onPressed: () {
                    Navigator.push(context, MaterialPageRoute(builder: (_) => const AuthScreen())).then((_) => setState(() {}));
                  },
                  child: Text(tr('تسجيل الدخول / إنشاء حساب', 'Sign In / Create Account')),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(tr('الملف الشخصي', 'Profile'), style: GoogleFonts.ibmPlexSansArabic(fontWeight: FontWeight.bold)),
        centerTitle: true,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Avatar + Name Card
          Center(
            child: Column(
              children: [
                GestureDetector(
                  onTap: _showAvatarPicker,
                  child: Stack(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(45),
                        child: Image.asset(
                          'assets/avatars/${profile?.avatarId ?? "m1"}.png',
                          width: 90,
                          height: 90,
                          fit: BoxFit.cover,
                        ),
                      ),
                      Positioned(
                        bottom: 0,
                        right: 0,
                        child: Container(
                          padding: const EdgeInsets.all(4),
                          decoration: const BoxDecoration(color: AppConstants.primary, shape: BoxShape.circle),
                          child: const Icon(Icons.edit, size: 16, color: Colors.white),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(profile?.displayName ?? '', style: GoogleFonts.ibmPlexSansArabic(fontSize: 18, fontWeight: FontWeight.bold)),
                    if (profile?.isAdmin == true) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(color: Colors.amber, borderRadius: BorderRadius.circular(8)),
                        child: const Text('Admin', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.brown)),
                      ),
                    ],
                  ],
                ),
                Text(profile?.email ?? '', style: const TextStyle(color: Colors.grey, fontSize: 13)),
              ],
            ),
          ),

          const SizedBox(height: 24),

          // Friend Code Share Card
          Card(
            color: AppConstants.cardSurface(context),
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: AppConstants.borderColor(context)),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(tr('كود الصداقة الخاص بك', 'Your Friend Code'), style: TextStyle(color: AppConstants.textSecondary(context), fontSize: 12)),
                      Text(profile?.friendCode ?? '', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppConstants.textPrimary(context))),
                    ],
                  ),
                  IconButton(
                    icon: Icon(Icons.copy, color: AppConstants.textPrimary(context)),
                    onPressed: () {
                      final code = profile?.friendCode ?? '';
                      if (code.isNotEmpty) {
                        Clipboard.setData(ClipboardData(text: code));
                      }
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(tr('تم نسخ كود الصداقة بنجاح', 'Friend code copied'))),
                      );
                    },
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 16),

          // PRIVACY SETTING CARD (Public vs Friends vs Private)
          Builder(
            builder: (context) {
              final currentPrivacy = profile?.privacyLevel ?? 'public';
              final primaryTxt = AppConstants.textPrimary(context);
              final secondaryTxt = AppConstants.textSecondary(context);
              final isDark = AppConstants.isDark(context);

              final String privacyDesc = currentPrivacy == 'public'
                  ? tr(
                      'عام: نقاطك وترتيبك يظهران للجميع في لوحة الصدارة العامة (ضمن نفس الجنس) وللأصدقاء.',
                      'Public: your points and rank appear on the global leaderboard (same gender) and to friends.',
                    )
                  : (currentPrivacy == 'friends'
                      ? tr(
                          'أصدقائي: نقاطك وترتيبك يظهران لأصدقائك المقبولين فقط ولا يظهران في الترتيب العام.',
                          'Friends: your points and rank appear only to accepted friends, hidden from the global rank.',
                        )
                      : tr(
                          'خاص: نقاطك وترتيبك مخفيان تماماً عن الجميع ولن يظهرا في أي لوحة صدارة.',
                          'Private: your points and rank are completely hidden from all leaderboards.',
                        ));

              Widget buildPrivacyOption(String level, String label, IconData icon) {
                final selected = currentPrivacy == level;
                final activeBg = isDark ? const Color(0xFFF3F4F6) : AppConstants.primary;
                final activeFg = isDark ? const Color(0xFF0E1117) : Colors.white;
                return Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: _savingPrivacy ? null : () => _setPrivacy(level),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
                      decoration: BoxDecoration(
                        color: selected ? activeBg : AppConstants.activeSurface(context),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: selected ? activeBg : AppConstants.borderColor(context),
                          width: selected ? 1.5 : 1,
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(icon, size: 15, color: selected ? activeFg : secondaryTxt),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              label,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: selected ? FontWeight.bold : FontWeight.w500,
                                color: selected ? activeFg : secondaryTxt,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }

              return Card(
                color: AppConstants.cardSurface(context),
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: BorderSide(color: AppConstants.borderColor(context)),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(tr('خصوصية إنجازك في لوحة المتصدرين:', 'Leaderboard Privacy:'), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: primaryTxt)),
                          if (_savingPrivacy)
                            const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          buildPrivacyOption('public', tr('عام', 'Public'), Icons.public),
                          const SizedBox(width: 6),
                          buildPrivacyOption('friends', tr('أصدقائي', 'Friends'), Icons.group),
                          const SizedBox(width: 6),
                          buildPrivacyOption('private', tr('خاص', 'Private'), Icons.lock),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                        decoration: BoxDecoration(
                          color: AppConstants.activeSurface(context),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: AppConstants.borderColor(context)),
                        ),
                        child: Text(
                          privacyDesc,
                          style: TextStyle(fontSize: 11, color: primaryTxt, height: 1.4),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),

          const SizedBox(height: 16),

          // Friends & Requests Shortcut
          ListTile(
            tileColor: AppConstants.cardSurface(context),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: AppConstants.borderColor(context)),
            ),
            leading: Icon(Icons.group_add, color: AppConstants.textPrimary(context)),
            title: Text(AppLocale.instance.tr('الأصدقاء وطلبات الصداقة', 'Friends & Requests'), style: TextStyle(fontWeight: FontWeight.bold, color: AppConstants.textPrimary(context))),
            subtitle: Text(AppLocale.instance.tr('إضافة صديق، قبول أو رفض الطلبات، وإزالة الأصدقاء', 'Add friends, accept or manage requests'), style: TextStyle(fontSize: 11, color: AppConstants.textSecondary(context))),
            trailing: Icon(Icons.arrow_forward_ios, size: 16, color: AppConstants.textSecondary(context)),
            onTap: () {
              Navigator.push(context, MaterialPageRoute(builder: (_) => const FriendsScreen()));
            },
          ),
          const SizedBox(height: 16),

          // Admin Dashboard Button (Only if user is Admin)
          if (profile?.isAdmin == true) ...[
            ListTile(
              tileColor: Colors.amber.withOpacity(0.1),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              leading: const Icon(Icons.admin_panel_settings, color: Colors.amber),
              title: Text(AppLocale.instance.tr('لوحة تحكم المسؤول (إدارة الأذكار)', 'Admin Dashboard'), style: const TextStyle(fontWeight: FontWeight.bold)),
              trailing: const Icon(Icons.arrow_forward_ios, size: 16),
              onTap: () {
                Navigator.push(context, MaterialPageRoute(builder: (_) => const AdminDashboardScreen()));
              },
            ),
            const SizedBox(height: 16),
          ],

          // Sign Out
          ListTile(
            tileColor: Colors.red.withOpacity(0.08),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            leading: const Icon(Icons.logout, color: Colors.red),
            title: Text(AppLocale.instance.tr('تسجيل الخروج', 'Sign Out'), style: const TextStyle(color: Colors.red, fontWeight: FontWeight.bold)),
            onTap: () async {
              await _service.signOut();
              setState(() {});
            },
          ),
        ],
      ),
    );
  }
}


