import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../core/constants/constants.dart';
import '../core/utils/app_locale.dart';
import '../core/utils/hijri_calendar.dart';
import '../core/utils/sun_times.dart';
import '../core/utils/prayer_times.dart';
import '../services/azan_audio_service.dart';
import '../services/notification_service.dart';
import 'azan_settings_screen.dart';
import 'notification_settings_screen.dart';

class PrayerTimesScreen extends StatefulWidget {
  const PrayerTimesScreen({super.key});

  @override
  State<PrayerTimesScreen> createState() => _PrayerTimesScreenState();
}

class _PrayerTimesScreenState extends State<PrayerTimesScreen> {
  final NotificationService _notif = NotificationService.instance;
  final AzanAudioService _audio = AzanAudioService.instance;

  Timer? _ticker;
  DateTime _now = DateTime.now();

  String _cityKey = SunTimesCalculator.defaultCityForLocalTimezone().key;
  String? _methodKey;
  bool _hanafiAsr = false;
  String _soundMode = 'azan';
  int _hijriOffset = 0;

  final Map<String, bool> _prayerFlags = {
    'fajr': true,
    'sunrise': true,
    'dhuhr': true,
    'asr': true,
    'maghrib': true,
    'isha': true,
  };

  @override
  void initState() {
    super.initState();
    _loadPrefs();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  Future<void> _loadPrefs() async {
    final cityKey = await _notif.getSelectedCityKey();
    final methodKey = await _notif.getPrayerMethodKey();
    final hanafi = await _notif.isHanafiAsr();
    final soundMode = await _notif.getPrayerSoundMode();
    final offset = await _notif.getHijriOffset();
    for (final k in _prayerFlags.keys.toList()) {
      _prayerFlags[k] = await _notif.isPrayerNotifEnabled(k);
    }
    if (!mounted) return;
    setState(() {
      _cityKey = cityKey;
      _methodKey = methodKey;
      _hanafiAsr = hanafi;
      _soundMode = soundMode;
      _hijriOffset = offset;
    });
  }

  String _formatTime(DateTime dt) {
    final isAr = AppLocale.instance.isAr;
    final h = dt.hour;
    final m = dt.minute.toString().padLeft(2, '0');
    final period = isAr ? (h >= 12 ? 'م' : 'ص') : (h >= 12 ? 'PM' : 'AM');
    final h12 = h == 0 ? 12 : (h > 12 ? h - 12 : h);
    return '$h12:$m $period';
  }

  String _formatCountdown(Duration d) {
    final totalSec = d.inSeconds.clamp(0, 86400 * 2);
    final hrs = (totalSec ~/ 3600).toString().padLeft(2, '0');
    final mins = ((totalSec % 3600) ~/ 60).toString().padLeft(2, '0');
    final secs = (totalSec % 60).toString().padLeft(2, '0');
    return '$hrs:$mins:$secs';
  }

  IconData _iconForPrayer(String key) {
    switch (key) {
      case 'fajr':
        return Icons.wb_twilight;
      case 'sunrise':
        return Icons.wb_sunny_outlined;
      case 'dhuhr':
        return Icons.light_mode;
      case 'asr':
        return Icons.wb_sunny;
      case 'maghrib':
        return Icons.nights_stay_outlined;
      case 'isha':
        return Icons.bedtime;
      default:
        return Icons.access_time;
    }
  }

  @override
  Widget build(BuildContext context) {
    final city = SunTimesCalculator.getCityByKey(_cityKey);
    final method = PrayerTimesCalculator.getMethodByKey(_methodKey, cityKey: city.key);
    final times = PrayerTimesCalculator.calculate(
      date: _now,
      city: city,
      method: method,
      hanafiAsr: _hanafiAsr,
    );
    final nextPrayer = PrayerTimesCalculator.getNextPrayer(
      now: _now,
      city: city,
      method: method,
      hanafiAsr: _hanafiAsr,
    );
    final remaining = nextPrayer.time.difference(_now);
    final hijri = HijriCalendar.fromGregorian(_now, offsetDays: _hijriOffset);

    final primaryTxt = AppConstants.textPrimary(context);
    final secondaryTxt = AppConstants.textSecondary(context);
    final tr = AppLocale.instance.tr;

    final isAr = AppLocale.instance.isAr;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          tr('مواقيت الصلاة والأذان', 'Prayer Times & Azan'),
          style: GoogleFonts.ibmPlexSansArabic(fontWeight: FontWeight.bold, fontSize: 18),
        ),
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.tune_rounded),
            tooltip: tr('شاشة الأذان والأصوات', 'Azan Screen & Voices'),
            onPressed: () async {
              await Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const AzanSettingsScreen()),
              );
              await _loadPrefs();
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // 1. Live Countdown Hero Card
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: AppConstants.heroGradient(context),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: AppConstants.borderColor(context)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.location_on, color: Colors.white70, size: 18),
                        const SizedBox(width: 6),
                        Text(city.localizedName(isAr), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
                      ],
                    ),
                    Text(hijri.shortLabel(isAr), style: const TextStyle(color: Colors.white70, fontSize: 12)),
                  ],
                ),
                const SizedBox(height: 16),
                Center(
                  child: Column(
                    children: [
                      Text(
                        nextPrayer.isFardPrayer
                            ? '${tr("الصلاة القادمة:", "Next Prayer:")} ${nextPrayer.localizedName(isAr)}'
                            : '${tr("الموعد القادم:", "Next:")} ${nextPrayer.localizedName(isAr)}',
                        style: GoogleFonts.ibmPlexSansArabic(color: Colors.white70, fontSize: 14),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _formatCountdown(remaining),
                        style: GoogleFonts.ibmPlexSansArabic(
                          color: Colors.white,
                          fontSize: 40,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 1.5,
                        ),
                      ),
                      Text(
                        '${tr("موعد الأذان:", "Azan at:")} ${_formatTime(nextPrayer.time)}',
                        style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                ValueListenableBuilder<bool>(
                  valueListenable: _audio.isPlaying,
                  builder: (context, playing, _) {
                    return SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: playing ? Colors.white : Colors.white.withOpacity(0.16),
                          foregroundColor: playing ? Colors.black87 : Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          elevation: 0,
                        ),
                        icon: Icon(playing ? Icons.stop_circle : Icons.volume_up),
                        label: Text(
                          playing
                              ? tr('إيقاف صوت الأذان', 'Stop Azan')
                              : tr('تشغيل الأذان المختار', 'Play Selected Azan'),
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                        ),
                        onPressed: () {
                          final track = _soundMode == 'silent' || _soundMode == 'default' ? 'azan' : _soundMode;
                          _audio.playSoundKey(track);
                        },
                      ),
                    );
                  },
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          // 2. All 5 Prayers + Sunrise Cards
          Card(
            elevation: 0,
            color: AppConstants.cardSurface(context),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(color: AppConstants.borderColor(context)),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(
                children: times.allEntries.map((entry) {
                  final isNext = entry.key == nextPrayer.key && entry.time.day == nextPrayer.time.day;
                  final isNotifOn = _prayerFlags[entry.key] ?? true;

                  return Container(
                    margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                    decoration: BoxDecoration(
                      color: isNext ? AppConstants.activeSurface(context) : Colors.transparent,
                      borderRadius: BorderRadius.circular(14),
                      border: isNext ? Border.all(color: AppConstants.borderColor(context)) : null,
                    ),
                    child: ListTile(
                      leading: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: isNext ? AppConstants.accentBg(context) : AppConstants.activeSurface(context),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(
                          _iconForPrayer(entry.key),
                          size: 20,
                          color: isNext ? Colors.white : secondaryTxt,
                        ),
                      ),
                      title: Row(
                        children: [
                          Text(
                            entry.localizedName(isAr),
                            style: TextStyle(
                              fontWeight: isNext ? FontWeight.bold : FontWeight.w600,
                              fontSize: isNext ? 16 : 15,
                              color: primaryTxt,
                            ),
                          ),
                          if (isNext) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                color: AppConstants.accentBg(context),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(tr('التالي', 'Next'), style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
                            ),
                          ],
                        ],
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            _formatTime(entry.time),
                            style: GoogleFonts.ibmPlexSansArabic(
                              fontWeight: isNext ? FontWeight.bold : FontWeight.w600,
                              fontSize: 15,
                              color: isNext ? primaryTxt : secondaryTxt,
                            ),
                          ),
                          const SizedBox(width: 6),
                          IconButton(
                            icon: Icon(
                              isNotifOn ? Icons.notifications_active : Icons.notifications_off_outlined,
                              color: isNotifOn ? primaryTxt : secondaryTxt,
                              size: 20,
                            ),
                            tooltip: isNotifOn ? tr('إيقاف التنبيه', 'Mute Alert') : tr('تفعيل التنبيه', 'Enable Alert'),
                            onPressed: () async {
                              await _notif.requestPermissions();
                              await _notif.setPrayerNotifEnabled(entry.key, !isNotifOn);
                              setState(() => _prayerFlags[entry.key] = !isNotifOn);
                            },
                          ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
          ),

          const SizedBox(height: 16),

          // 3. Azan Sound, Fixed Countdown & Calculation Settings
          Card(
            elevation: 0,
            color: AppConstants.cardSurface(context),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(color: AppConstants.borderColor(context)),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(tr('إعدادات الأذان والإشعارات', 'Azan & Notification Settings'), style: GoogleFonts.ibmPlexSansArabic(fontWeight: FontWeight.bold, fontSize: 16, color: primaryTxt)),
                  const Divider(height: 22),

                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.notifications_active_outlined, color: AppConstants.secondary),
                    title: Text(
                      tr('إعدادات الإشعارات الشاملة', 'All Notification Settings'),
                      style: GoogleFonts.ibmPlexSansArabic(fontWeight: FontWeight.bold, fontSize: 13, color: primaryTxt),
                    ),
                    subtitle: Text(
                      tr('تم تجميع إعدادات الإشعار الثابت وتنبيهات الصلوات في الإعدادات', 'Manage sticky prayer bar and all prayer alerts in Settings'),
                      style: TextStyle(fontSize: 11, color: secondaryTxt),
                    ),
                    trailing: Icon(Icons.chevron_right, color: secondaryTxt),
                    onTap: () async {
                      await Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const NotificationSettingsScreen()),
                      );
                      await _loadPrefs();
                    },
                  ),

                  const Divider(height: 20),

                  Text(tr('صوت وشاشة الأذان الكاملة:', 'Azan Voice & Wall Screen:'), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: primaryTxt)),
                  const SizedBox(height: 8),
                  InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () async {
                      await Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const AzanSettingsScreen()),
                      );
                      await _loadPrefs();
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      decoration: BoxDecoration(
                        color: AppConstants.activeSurface(context),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppConstants.borderColor(context)),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.tune, color: AppConstants.secondary, size: 22),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  tr('تخصيص صوت المؤذن وشاشة الأذان', 'Customize Muezzin & Azan Screen'),
                                  style: GoogleFonts.ibmPlexSansArabic(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13,
                                    color: primaryTxt,
                                  ),
                                ),
                                Text(
                                  '${tr("المؤذن المختار:", "Selected Voice:")} ${AzanAudioService.findTrack(_soundMode).localizedTitle(isAr)}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontSize: 11, color: secondaryTxt),
                                ),
                              ],
                            ),
                          ),
                          Icon(Icons.chevron_right, color: secondaryTxt),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          icon: const Icon(Icons.play_arrow, size: 18),
                          label: Text(tr('معاينة الصوت', 'Preview Sound'), style: const TextStyle(fontSize: 12)),
                          onPressed: () {
                            final track = _soundMode == 'silent' || _soundMode == 'default' ? 'azan' : _soundMode;
                            _audio.playSoundKey(track);
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          icon: const Icon(Icons.fullscreen, size: 18),
                          label: Text(tr('معاينة الشاشة', 'Preview Screen'), style: const TextStyle(fontSize: 12)),
                          onPressed: () => _notif.previewAzanOverlay(),
                        ),
                      ),
                    ],
                  ),

                  const Divider(height: 28),

                  DropdownButtonFormField<String>(
                    value: city.key,
                    decoration: InputDecoration(
                      labelText: tr('المدينة', 'City'),
                      prefixIcon: const Icon(Icons.location_city),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    items: SunTimesCalculator.cities
                        .map((c) => DropdownMenuItem(value: c.key, child: Text(c.localizedName(isAr), style: TextStyle(fontSize: 13, color: primaryTxt))))
                        .toList(),
                    onChanged: (val) async {
                      if (val != null) {
                        await _notif.setSelectedCityKey(val);
                        setState(() => _cityKey = val);
                      }
                    },
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    value: method.key,
                    decoration: InputDecoration(
                      labelText: tr('طريقة حساب المواقيت', 'Calculation Method'),
                      prefixIcon: const Icon(Icons.calculate_outlined),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    items: PrayerTimesCalculator.methods
                        .map((m) => DropdownMenuItem(value: m.key, child: Text(m.localizedName(isAr), style: TextStyle(fontSize: 12, color: primaryTxt))))
                        .toList(),
                    onChanged: (val) async {
                      if (val != null) {
                        await _notif.setPrayerMethodKey(val);
                        setState(() => _methodKey = val);
                      }
                    },
                  ),
                  const SizedBox(height: 8),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(tr('المذهب الحنفي لصلاة العصر', 'Hanafi Asr Calculation'), style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: primaryTxt)),
                    subtitle: Text(tr('افتراضي: مذهب الجمهور (الشافعي والمالكي والحنبلي)', "Default: Majority (Shafi'i, Maliki & Hanbali)"), style: TextStyle(fontSize: 11, color: secondaryTxt)),
                    value: _hanafiAsr,
                    onChanged: (val) async {
                      await _notif.setHanafiAsr(val);
                      setState(() => _hanafiAsr = val);
                    },
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
