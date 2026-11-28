import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/models.dart';
import '../core/utils/app_locale.dart';
import '../core/utils/hijri_calendar.dart';

class SupabaseService extends ChangeNotifier {
  static final SupabaseService instance = SupabaseService._internal();
  SupabaseService._internal();

  final SupabaseClient client = Supabase.instance.client;
  ProfileModel? currentProfile;
  User? get currentUser => client.auth.currentUser;

  static const List<WorshipTaskModel> worshipTasks = [
    WorshipTaskModel(
      key: 'fajr',
      title: 'صلاة الفجر',
      titleEn: 'Fajr Prayer',
      subtitle: 'في أول وقتها مع ركعتي الفجر',
      subtitleEn: 'On time with the two Sunnah rak\'ahs',
      points: 10,
      category: 'prayers',
      categoryName: 'الصلوات المفروضة',
      categoryNameEn: 'Obligatory Prayers',
      icon: 'wb_twilight',
    ),
    WorshipTaskModel(
      key: 'dhuhr',
      title: 'صلاة الظهر',
      titleEn: 'Dhuhr Prayer',
      subtitle: 'الفريضة والسنن الرواتب القبلية والبعدية',
      subtitleEn: 'Obligatory prayer with before & after Sunnahs',
      points: 10,
      category: 'prayers',
      categoryName: 'الصلوات المفروضة',
      categoryNameEn: 'Obligatory Prayers',
      icon: 'light_mode',
    ),
    WorshipTaskModel(
      key: 'asr',
      title: 'صلاة العصر',
      titleEn: 'Asr Prayer',
      subtitle: 'الصلاة الوسطى في أول وقتها',
      subtitleEn: 'The middle prayer at its earliest time',
      points: 10,
      category: 'prayers',
      categoryName: 'الصلوات المفروضة',
      categoryNameEn: 'Obligatory Prayers',
      icon: 'wb_sunny',
    ),
    WorshipTaskModel(
      key: 'maghrib',
      title: 'صلاة المغرب',
      titleEn: 'Maghrib Prayer',
      subtitle: 'الفريضة وركعتا السُنّة البعدية',
      subtitleEn: 'Obligatory prayer with two Sunnah rak\'ahs',
      points: 10,
      category: 'prayers',
      categoryName: 'الصلوات المفروضة',
      categoryNameEn: 'Obligatory Prayers',
      icon: 'wb_twilight',
    ),
    WorshipTaskModel(
      key: 'isha',
      title: 'صلاة العشاء',
      titleEn: 'Isha Prayer',
      subtitle: 'الفريضة وسُنّة العشاء وركعة الوتر',
      subtitleEn: 'Obligatory prayer with Sunnah & Witr',
      points: 10,
      category: 'prayers',
      categoryName: 'الصلوات المفروضة',
      categoryNameEn: 'Obligatory Prayers',
      icon: 'bedtime',
    ),
    WorshipTaskModel(
      key: 'qiyam',
      title: 'قيام الليل والتهجد',
      titleEn: 'Qiyam al-Layl & Tahajjud',
      subtitle: 'ركعتان في جوف الليل والوتر وسؤال المغفرة',
      subtitleEn: 'Late-night prayers, Witr, and seeking forgiveness',
      points: 30,
      category: 'nawafil',
      categoryName: 'النوافل والسنن',
      categoryNameEn: 'Voluntary Prayers',
      icon: 'nights_stay',
    ),
    WorshipTaskModel(
      key: 'morning_adhkar',
      title: 'أذكار الصباح',
      titleEn: 'Morning Adhkar',
      subtitle: 'حرز المسلم وحصنه المنيع طوال نهاره',
      subtitleEn: 'Your spiritual protection throughout the day',
      points: 15,
      category: 'adhkar',
      categoryName: 'الأذكار المأثورة',
      categoryNameEn: 'Daily Adhkar',
      icon: 'wb_sunny',
    ),
    WorshipTaskModel(
      key: 'evening_adhkar',
      title: 'أذكار المساء',
      titleEn: 'Evening Adhkar',
      subtitle: 'سكينة وطمأنينة وحفظ تام حتى الصباح',
      subtitleEn: 'Tranquility and protection until morning',
      points: 15,
      category: 'adhkar',
      categoryName: 'الأذكار المأثورة',
      categoryNameEn: 'Daily Adhkar',
      icon: 'nights_stay',
    ),
    WorshipTaskModel(
      key: 'quran_wird',
      title: 'الورد القرآني اليومي',
      titleEn: 'Daily Quran Wird',
      subtitle: 'تلاوة جزء أو حزب بتدبر وحضور قلب',
      subtitleEn: 'Reciting your daily Quran portion with reflection',
      points: 25,
      category: 'quran',
      categoryName: 'القرآن الكريم',
      categoryNameEn: 'Noble Quran',
      icon: 'menu_book',
    ),
    WorshipTaskModel(
      key: 'daily_sadaqah',
      title: 'صدقة اليوم',
      titleEn: 'Daily Charity (Sadaqah)',
      subtitle: 'إطعام، تفريج كربة، أو تبسم وكلمة طيبة',
      subtitleEn: 'Charity, kindness, or a good word',
      points: 20,
      category: 'charity',
      categoryName: 'البر والإنفاق',
      categoryNameEn: 'Charity & Kindness',
      icon: 'volunteer_activism',
    ),
  ];

  static const int totalMaxDailyPoints = 155;

  static const WorshipTaskModel _fastingMonThuTemplate = WorshipTaskModel(
    key: 'fasting_mon_thu',
    title: 'صيام الإثنين والخميس',
    titleEn: 'Monday & Thursday Fasting',
    subtitle: 'تُعرض الأعمال يومي الإثنين والخميس فأحب أن يُعرض عملي وأنا صائم',
    subtitleEn: 'Deeds are presented on Mondays and Thursdays',
    points: 25,
    category: 'fasting',
    categoryName: 'صيام التطوع والسنة',
    categoryNameEn: 'Voluntary Fasting',
    icon: 'wb_twilight',
  );

  static const WorshipTaskModel _fastingAyyamBeedTemplate = WorshipTaskModel(
    key: 'fasting_ayyam_beed',
    title: 'صيام الأيام البيض (١٣-١٤-١٥)',
    titleEn: 'White Days Fasting (13-14-15)',
    subtitle: '',
    subtitleEn: '',
    points: 30,
    category: 'fasting',
    categoryName: 'صيام التطوع والسنة',
    categoryNameEn: 'Voluntary Fasting',
    icon: 'brightness_3',
  );

  static List<WorshipTaskModel> getTodayWorshipTasks({int hijriOffset = 0, DateTime? date}) {
    final target = date ?? DateTime.now();
    final hijri = HijriCalendar.fromGregorian(target, offsetDays: hijriOffset);
    final List<WorshipTaskModel> list = List<WorshipTaskModel>.from(worshipTasks);

    if (hijri.isRecommendedMonThu) {
      list.add(WorshipTaskModel(
        key: _fastingMonThuTemplate.key,
        title: hijri.isMonday ? 'صيام يوم الإثنين (سُنّة)' : 'صيام يوم الخميس (سُنّة)',
        titleEn: hijri.isMonday ? 'Monday Sunnah Fasting' : 'Thursday Sunnah Fasting',
        subtitle: _fastingMonThuTemplate.subtitle,
        subtitleEn: _fastingMonThuTemplate.subtitleEn,
        points: _fastingMonThuTemplate.points,
        category: _fastingMonThuTemplate.category,
        categoryName: _fastingMonThuTemplate.categoryName,
        categoryNameEn: _fastingMonThuTemplate.categoryNameEn,
        icon: _fastingMonThuTemplate.icon,
      ));
    }

    if (hijri.isRecommendedAyyamBeed) {
      list.add(WorshipTaskModel(
        key: _fastingAyyamBeedTemplate.key,
        title: 'صيام الأيام البيض (${hijri.day} ${hijri.monthName})',
        titleEn: 'White Days Fasting (${hijri.day} ${hijri.monthNameEn})',
        subtitle: _fastingAyyamBeedTemplate.subtitle,
        subtitleEn: _fastingAyyamBeedTemplate.subtitleEn,
        points: _fastingAyyamBeedTemplate.points,
        category: _fastingAyyamBeedTemplate.category,
        categoryName: _fastingAyyamBeedTemplate.categoryName,
        categoryNameEn: _fastingAyyamBeedTemplate.categoryNameEn,
        icon: _fastingAyyamBeedTemplate.icon,
      ));
    }

    return list;
  }

  static int getTodayMaxDailyPoints({int hijriOffset = 0, DateTime? date}) {
    return getTodayWorshipTasks(hijriOffset: hijriOffset, date: date)
        .fold<int>(0, (sum, t) => sum + t.points);
  }

  static WorshipTaskModel? findTaskByKey(String key, {int hijriOffset = 0}) {
    final all = [...worshipTasks, _fastingMonThuTemplate, _fastingAyyamBeedTemplate];
    for (final t in all) {
      if (t.key == key) return t;
    }
    return null;
  }

  Future<void> init() async {
    client.auth.onAuthStateChange.listen((data) async {
      if (data.session != null) {
        await loadCurrentProfile();
      } else {
        currentProfile = null;
      }
      notifyListeners();
    });

    if (currentUser != null) {
      await loadCurrentProfile();
    }
  }

  Future<ProfileModel?> loadCurrentProfile() async {
    final user = currentUser;
    if (user == null) return null;
    try {
      final prefs = await SharedPreferences.getInstance();
      final meta = user.userMetadata ?? const <String, dynamic>{};
      final cachedAvatar = meta['avatar_id']?.toString() ?? prefs.getString('profile_avatar_${user.id}');
      final cachedGender = meta['gender']?.toString() ?? prefs.getString('profile_gender_${user.id}');
      final cachedPrivacy = meta['privacy_level']?.toString() ?? prefs.getString('profile_privacy_${user.id}');

      final res = await client
          .from('profiles')
          .select('*')
          .eq('id', user.id)
          .maybeSingle();

      if (res != null) {
        currentProfile = ProfileModel.fromJson(
          res,
          fallbackAvatarId: cachedAvatar,
          fallbackGender: cachedGender,
          fallbackPrivacy: cachedPrivacy,
        );
      } else {
        currentProfile = ProfileModel(
          id: user.id,
          email: user.email ?? '',
          displayName: meta['display_name'] ?? 'مستخدم',
          avatarId: cachedAvatar ?? 'm1',
          gender: cachedGender ?? 'male',
          friendCode: 'ADK-${user.id.substring(0, 4).toUpperCase()}',
          role: 'user',
          privacyLevel: cachedPrivacy ?? 'public',
          totalPoints: 0,
          streakCount: 0,
        );
      }
      notifyListeners();
      return currentProfile;
    } catch (e) {
      debugPrint('Error loading profile: $e');
      return null;
    }
  }

  // ================= AUTH =================
  Future<AuthResponse> signUp({
    required String email,
    required String password,
    required String displayName,
    required String gender,
    required String avatarId,
  }) async {
    final res = await client.auth.signUp(
      email: email,
      password: password,
      emailRedirectTo: 'https://moamenmoheb.github.io/adhkar-manager/auth-confirm.html',
      data: {
        'display_name': displayName,
        'full_name': displayName,
        'gender': gender,
        'avatar_id': avatarId,
      },
    );
    if (res.session != null) {
      await loadCurrentProfile();
    }
    return res;
  }

  Future<void> signIn({
    required String email,
    required String password,
  }) async {
    await client.auth.signInWithPassword(email: email, password: password);
    await loadCurrentProfile();
  }

  Future<void> signOut() async {
    await client.auth.signOut();
    currentProfile = null;
    notifyListeners();
  }

  Future<void> updatePrivacyLevel(String level) async {
    final user = currentUser;
    if (user == null) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('profile_privacy_${user.id}', level);
    currentProfile = currentProfile?.copyWith(privacyLevel: level);
    notifyListeners();

    try {
      await client.auth.updateUser(UserAttributes(data: {'privacy_level': level}));
    } catch (e) {
      debugPrint('Auth metadata privacy sync notice: $e');
    }

    try {
      await client
          .from('profiles')
          .update({'privacy_level': level, 'updated_at': DateTime.now().toIso8601String()})
          .eq('id', user.id);
    } on PostgrestException catch (e) {
      if (e.code != 'PGRST204') rethrow;
    }
    await loadCurrentProfile();
  }

  Future<void> updateAvatar(String avatarId) async {
    final user = currentUser;
    if (user == null) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('profile_avatar_${user.id}', avatarId);
    currentProfile = currentProfile?.copyWith(avatarId: avatarId);
    notifyListeners();

    try {
      await client.auth.updateUser(UserAttributes(data: {'avatar_id': avatarId}));
    } catch (e) {
      debugPrint('Auth metadata avatar sync notice: $e');
    }

    final nowIso = DateTime.now().toIso8601String();
    try {
      await client
          .from('profiles')
          .update({'avatar_id': avatarId, 'avatar_url': 'avatar:$avatarId', 'updated_at': nowIso})
          .eq('id', user.id);
    } on PostgrestException catch (e) {
      if (e.code == 'PGRST204') {
        // Fallback for schemas that do not yet have the avatar_id column.
        await client
            .from('profiles')
            .update({'avatar_url': 'avatar:$avatarId', 'updated_at': nowIso})
            .eq('id', user.id);
      } else {
        rethrow;
      }
    }
    await loadCurrentProfile();
  }

  Future<void> updateGender(String gender) async {
    final user = currentUser;
    if (user == null) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('profile_gender_${user.id}', gender);
    currentProfile = currentProfile?.copyWith(gender: gender);
    notifyListeners();

    try {
      await client.auth.updateUser(UserAttributes(data: {'gender': gender}));
    } catch (e) {
      debugPrint('Auth metadata gender sync notice: $e');
    }

    try {
      await client
          .from('profiles')
          .update({'gender': gender, 'updated_at': DateTime.now().toIso8601String()})
          .eq('id', user.id);
    } on PostgrestException catch (e) {
      if (e.code != 'PGRST204') rethrow;
    }
    await loadCurrentProfile();
  }

  // ================= WORSHIP =================
  String getTodayDateString() {
    final now = DateTime.now();
    return "${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}";
  }

  Future<Map<String, bool>> getTodayWorshipStatus() async {
    final todayStr = getTodayDateString();
    final prefs = await SharedPreferences.getInstance();
    final localStr = prefs.getString('worship_$todayStr');
    Map<String, bool> map = {};
    if (localStr != null) {
      final decoded = jsonDecode(localStr) as Map<String, dynamic>;
      map = decoded.map((k, v) => MapEntry(k, v == true));
    }

    if (currentUser != null) {
      try {
        final res = await client
            .from('daily_worship_logs')
            .select('worship_key')
            .eq('user_id', currentUser!.id)
            .eq('log_date', todayStr);

        for (var row in (res as List)) {
          map[row['worship_key']] = true;
        }
        await prefs.setString('worship_$todayStr', jsonEncode(map));
      } catch (e) {
        debugPrint('Error fetching logs: $e');
      }
    }
    return map;
  }

  Future<void> toggleWorshipTask(String key, bool isCompleted) async {
    final todayStr = getTodayDateString();
    final prefs = await SharedPreferences.getInstance();
    final map = await getTodayWorshipStatus();
    if (isCompleted) {
      map[key] = true;
    } else {
      map.remove(key);
    }
    await prefs.setString('worship_$todayStr', jsonEncode(map));
    notifyListeners();

    if (currentUser != null) {
      try {
        final task = findTaskByKey(key);
        if (task == null) return;
        if (isCompleted) {
          await client.from('daily_worship_logs').upsert({
            'user_id': currentUser!.id,
            'log_date': todayStr,
            'worship_key': key,
            'points': task.points,
          }, onConflict: 'user_id,log_date,worship_key');
        } else {
          await client
              .from('daily_worship_logs')
              .delete()
              .eq('user_id', currentUser!.id)
              .eq('log_date', todayStr)
              .eq('worship_key', key);
        }
        await loadCurrentProfile();
      } catch (e) {
        debugPrint('Failed to sync worship to supabase: $e');
      }
    }
  }

  // ================= FRIENDSHIPS & SOCIAL =================
  Future<String> sendFriendRequestByCode(String code) async {
    final tr = AppLocale.instance.tr;
    if (currentUser == null) throw Exception(tr('يجب تسجيل الدخول لإرسال طلب صداقة', 'Please sign in to send friend requests'));
    final cleanCode = code.trim().toUpperCase();
    if (cleanCode.isEmpty) throw Exception(tr('يرجى إدخال كود الصداقة', 'Please enter a friend code'));

    final target = await client
        .from('profiles')
        .select('id, display_name, friend_code')
        .eq('friend_code', cleanCode)
        .maybeSingle();

    if (target == null) throw Exception(tr('لم يتم العثور على مستخدم بهذا الكود', 'No user found with that code'));
    final targetId = target['id'] as String;
    final targetName = (target['display_name'] ?? tr('المستخدم', 'User')).toString();
    if (targetId == currentUser!.id) throw Exception(tr('لا يمكنك إرسال طلب صداقة لنفسك', 'You cannot send a friend request to yourself'));

    final existing = await client
        .from('friendships')
        .select('id, status, user_id, friend_id')
        .or('and(user_id.eq.${currentUser!.id},friend_id.eq.$targetId),and(user_id.eq.$targetId,friend_id.eq.${currentUser!.id})')
        .maybeSingle();

    if (existing != null) {
      final status = existing['status']?.toString();
      if (status == 'accepted') {
        throw Exception(tr('أنت و $targetName أصدقاء بالفعل!', 'You and $targetName are already friends!'));
      } else if (status == 'pending') {
        if (existing['user_id'] == currentUser!.id) {
          throw Exception(tr('تم إرسال طلب الصداقة مسبقاً وهو بانتظار القبول', 'Friend request already sent and pending'));
        } else {
          await respondToFriendRequest(existing['id'].toString(), true);
          return tr('تم قبول طلب الصداقة الوارد من $targetName مباشرة!', 'Accepted incoming friend request from $targetName!');
        }
      } else if (status == 'declined') {
        await client.from('friendships').delete().eq('id', existing['id']);
      }
    }

    await client.from('friendships').insert({
      'user_id': currentUser!.id,
      'friend_id': targetId,
      'status': 'pending',
    });
    return tr('تم إرسال طلب الصداقة إلى $targetName بنجاح', 'Friend request sent to $targetName');
  }

  Future<List<Map<String, dynamic>>> fetchFriendRequests() async {
    if (currentUser == null) return [];
    try {
      final res = await client
          .from('friendships')
          .select('id, user_id, status, sender:profiles!friendships_user_id_fkey(id, display_name, avatar_id, friend_code, total_points, streak_count)')
          .eq('friend_id', currentUser!.id)
          .eq('status', 'pending');
      return List<Map<String, dynamic>>.from(res);
    } catch (e) {
      debugPrint('Error fetching requests: $e');
      return [];
    }
  }

  Future<List<Map<String, dynamic>>> fetchSentFriendRequests() async {
    if (currentUser == null) return [];
    try {
      final res = await client
          .from('friendships')
          .select('id, friend_id, status, recipient:profiles!friendships_friend_id_fkey(id, display_name, avatar_id, friend_code, total_points, streak_count)')
          .eq('user_id', currentUser!.id)
          .eq('status', 'pending');
      return List<Map<String, dynamic>>.from(res);
    } catch (e) {
      debugPrint('Error fetching sent requests: $e');
      return [];
    }
  }

  Future<void> respondToFriendRequest(String id, bool accept) async {
    if (accept) {
      await client
          .from('friendships')
          .update({'status': 'accepted', 'updated_at': DateTime.now().toIso8601String()})
          .eq('id', id);
    } else {
      await client.from('friendships').delete().eq('id', id);
    }
    notifyListeners();
  }

  Future<void> removeFriend(String friendshipId) async {
    if (currentUser == null) return;
    await client.from('friendships').delete().eq('id', friendshipId);
    notifyListeners();
  }

  Future<List<Map<String, dynamic>>> fetchFriendsWithIds() async {
    if (currentUser == null) return [];
    try {
      final res = await client
          .from('friendships')
          .select('id, user_id, friend_id, requester:profiles!friendships_user_id_fkey(*), recipient:profiles!friendships_friend_id_fkey(*)')
          .eq('status', 'accepted')
          .or('user_id.eq.${currentUser!.id},friend_id.eq.${currentUser!.id}');

      final List<Map<String, dynamic>> list = [];
      for (var f in res) {
        final profileData = f['user_id'] == currentUser!.id ? f['recipient'] : f['requester'];
        if (profileData != null) {
          list.add({
            'friendship_id': f['id'].toString(),
            'profile': ProfileModel.fromJson(profileData),
          });
        }
      }
      return list;
    } catch (e) {
      debugPrint('Error fetching friends with ids: $e');
      return [];
    }
  }

  Future<List<ProfileModel>> fetchFriendsList() async {
    final rows = await fetchFriendsWithIds();
    return rows.map((r) => r['profile'] as ProfileModel).toList();
  }

  // ================= LEADERBOARD =================
  Future<List<LeaderboardEntry>> fetchLeaderboard({
    required String timeframe,
    required bool onlyFriends,
    required String gender,
  }) async {
    if (currentUser == null && !onlyFriends) {
      return [];
    }
    final lockedGender = currentProfile?.gender ??
        currentUser?.userMetadata?['gender']?.toString() ??
        gender;
    try {
      final res = await client.rpc('get_leaderboard', params: {
        'p_timeframe': timeframe,
        'p_user_id': currentUser?.id,
        'p_only_friends': onlyFriends,
        'p_gender': lockedGender,
      });

      if (res is List) {
        return res.map((item) => LeaderboardEntry.fromJson(item)).toList();
      }
    } catch (e) {
      debugPrint('RPC get_leaderboard error: $e');
    }

    // Fallback when offline (strictly matches user's own gender)
    return [
      LeaderboardEntry(
        userId: '1',
        displayName: lockedGender == 'male' ? 'عبدالرحمن محمد' : 'فاطمة الزهراء',
        avatarId: lockedGender == 'male' ? 'm1' : 'f1',
        gender: lockedGender,
        friendCode: 'ADK-7A8B',
        role: 'user',
        points: 145,
        streakCount: 14,
        rank: 1,
        isFriend: true,
      ),
    ];
  }

  // ================= ADHKAR CRUD (ADMIN) =================
  Future<List<DhikrModel>> fetchAdhkar() async {
    final Map<String, DhikrModel> merged = {};

    // 1. Load bundled local Adhkar & Hadiths database (includes full Morning/Evening Azkar)
    try {
      final rawJson = await rootBundle.loadString('assets/data/adhkar_data.json');
      final decoded = jsonDecode(rawJson) as Map<String, dynamic>;
      final items = decoded['adhkar'] as List<dynamic>? ?? [];
      for (final raw in items) {
        final model = DhikrModel.fromJson(raw as Map<String, dynamic>);
        if (model.status == 'active') {
          merged[model.id] = model;
        }
      }
    } catch (e) {
      debugPrint('Error loading bundled adhkar_data.json: $e');
    }

    // 2. Overlay / merge any remote Adhkar from Supabase if available
    try {
      final res = await client.from('adhkar').select('*').order('created_at', ascending: true);
      if (res is List && res.isNotEmpty) {
        for (final item in res) {
          final model = DhikrModel.fromJson(item as Map<String, dynamic>);
          if (model.status == 'active') {
            merged[model.id] = model;
          }
        }
      }
    } catch (e) {
      debugPrint('Remote adhkar table notice: $e');
    }

    if (merged.isNotEmpty) {
      return merged.values.toList();
    }

    // Minimal emergency fallback
    return [
      DhikrModel(
        id: 'dhikr-1',
        adminTitle: 'الكلمتان الحبيبتان إلى الرحمن',
        text: 'سُبْحَانَ اللَّهِ وَبِحَمْدِهِ، سُبْحَانَ اللَّهِ الْعَظِيمِ',
        category: 'general',
        repeats: 100,
        virtue: 'كلمتان خفيفتان على اللسان، ثقيلتان في الميزان، حبيبتان إلى الرحمن.',
        status: 'active',
      ),
    ];
  }

  Future<void> saveDhikr(DhikrModel dhikr) async {
    await client.from('adhkar').upsert(dhikr.toJson());
    notifyListeners();
  }

  Future<void> deleteDhikr(String id) async {
    await client.from('adhkar').delete().eq('id', id);
    notifyListeners();
  }
}
