import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:latlong2/latlong.dart' show LatLng;
import '../core/constants/constants.dart';
import '../core/utils/app_locale.dart';
import '../core/utils/qibla_calculator.dart';

class QiblaScreen extends StatefulWidget {
  final bool isActive;

  const QiblaScreen({super.key, this.isActive = true});

  @override
  State<QiblaScreen> createState() => _QiblaScreenState();
}

class _QiblaScreenState extends State<QiblaScreen> with WidgetsBindingObserver {
  static const EventChannel _compassEvents =
      EventChannel('com.moamenmoheb.adhkar_sanctuary/qibla_compass');
  static const MethodChannel _locationChannel =
      MethodChannel('com.moamenmoheb.adhkar_sanctuary/qibla_location');

  final MapController _mapController = MapController();
  bool _mapReady = false;
  StreamSubscription<dynamic>? _compassSub;

  double? _lat;
  double? _lng;
  bool _permissionChecked = false;
  bool _hasLocationPermission = false;
  bool _gpsAttempted = false;
  bool _fetchingGps = false;

  double _declinationDeg = 0.0;
  double _magneticHeading = 0.0;
  int _accuracy = 2; // 0=unreliable, 1=low, 2=medium, 3=high, -1=none
  bool _hasSensor = true;
  bool _wasAligned = false;

  bool get _hasGpsFix => _lat != null && _lng != null;
  bool get _hasAccuracyWarning => !_hasSensor || _accuracy <= 1;
  bool get _canApplyQibla =>
      _hasLocationPermission && _hasGpsFix && !_hasAccuracyWarning;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    AppLocale.instance.addListener(_onLocaleChanged);
    if (widget.isActive) {
      _checkPermissionAndFetch();
      _startCompassStream();
    }
  }

  void _onLocaleChanged() {
    if (mounted) setState(() {});
  }

  @override
  void didUpdateWidget(covariant QiblaScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isActive && !oldWidget.isActive) {
      _checkPermissionAndFetch(autoRequest: !_permissionChecked);
      _startCompassStream();
    } else if (!widget.isActive && oldWidget.isActive) {
      _compassSub?.cancel();
      _compassSub = null;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    AppLocale.instance.removeListener(_onLocaleChanged);
    _compassSub?.cancel();
    _mapController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!widget.isActive) return;
    // Re-check permission and GPS automatically if user returns from App Settings
    if (state == AppLifecycleState.resumed) {
      _checkPermissionAndFetch(autoRequest: false);
    }
  }

  Future<void> _checkPermissionAndFetch({bool autoRequest = true}) async {
    bool granted = false;
    try {
      granted =
          await _locationChannel.invokeMethod<bool>('hasLocationPermission') ?? false;
    } catch (_) {
      granted = false;
    }
    if (!mounted) return;
    setState(() {
      _permissionChecked = true;
      _hasLocationPermission = granted;
    });
    if (granted) {
      await _refreshGpsLocation();
    } else if (autoRequest) {
      await _refreshGpsLocation();
    }
  }

  Future<void> _updateDeclination() async {
    final lat = _lat;
    final lng = _lng;
    if (lat == null || lng == null) return;
    try {
      final decl = await _locationChannel.invokeMethod<double>('getDeclination', {
        'lat': lat,
        'lng': lng,
      });
      if (decl != null && mounted) {
        setState(() => _declinationDeg = decl);
      }
    } catch (_) {
      // Non-fatal fallback: 0° declination
    }
  }

  Future<void> _refreshGpsLocation() async {
    if (_fetchingGps) return;
    setState(() => _fetchingGps = true);
    try {
      final res =
          await _locationChannel.invokeMapMethod<String, dynamic>('getCurrentLocation');
      final bool granted =
          await _locationChannel.invokeMethod<bool>('hasLocationPermission') ?? false;
      if (!mounted) return;

      if (granted && res != null && res['lat'] != null && res['lng'] != null) {
        final newLat = (res['lat'] as num).toDouble();
        final newLng = (res['lng'] as num).toDouble();
        setState(() {
          _permissionChecked = true;
          _hasLocationPermission = true;
          _gpsAttempted = true;
          _lat = newLat;
          _lng = newLng;
        });
        if (_mapReady) {
          _fitRouteOnMap(_mapController, newLat, newLng);
        }
        await _updateDeclination();
      } else {
        setState(() {
          _permissionChecked = true;
          _hasLocationPermission = granted;
          _gpsAttempted = true;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _permissionChecked = true;
          _gpsAttempted = true;
        });
      }
    } finally {
      if (mounted) setState(() => _fetchingGps = false);
    }
  }

  Future<void> _openAppSettings() async {
    try {
      await _locationChannel.invokeMethod('openAppSettings');
    } catch (_) {}
  }

  void _startCompassStream() {
    _compassSub?.cancel();
    _compassSub = _compassEvents.receiveBroadcastStream().listen(
      (event) {
        if (!mounted || event is! Map) return;
        final hasSensor = (event['hasSensor'] as bool?) ?? true;
        final heading = (event['heading'] as num?)?.toDouble() ?? 0.0;
        final accuracy = (event['accuracy'] as num?)?.toInt() ?? 2;

        final bool canApplyNow =
            _hasLocationPermission && _hasGpsFix && hasSensor && accuracy >= 2;
        if (canApplyNow) {
          final trueHeading = (heading + _declinationDeg + 360.0) % 360.0;
          final qiblaBearing = QiblaCalculator.bearingToKaaba(_lat!, _lng!);
          final delta = QiblaCalculator.signedDeltaDegrees(trueHeading, qiblaBearing);
          final alignedNow = delta.abs() <= 3.0;
          if (alignedNow && !_wasAligned) {
            HapticFeedback.mediumImpact();
          }
          _wasAligned = alignedNow;
        } else {
          _wasAligned = false;
        }

        setState(() {
          _hasSensor = hasSensor;
          _magneticHeading = heading;
          _accuracy = accuracy;
        });
      },
      onError: (_) {
        if (mounted) {
          setState(() {
            _hasSensor = false;
            _accuracy = -1;
            _wasAligned = false;
          });
        }
      },
    );
  }

  void _showCalibrationSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppConstants.cardSurface(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => const _CalibrationSheet(),
    );
  }

  void _fitRouteOnMap(
    MapController controller,
    double lat,
    double lng, {
    EdgeInsets padding = const EdgeInsets.all(38),
  }) {
    final bounds = LatLngBounds.fromPoints([
      LatLng(lat, lng),
      const LatLng(QiblaCalculator.kaabaLat, QiblaCalculator.kaabaLng),
    ]);
    controller.fitCamera(
      CameraFit.bounds(
        bounds: bounds,
        padding: padding,
        maxZoom: 15.5,
      ),
    );
  }

  void _openFullscreenMap(double qiblaBearing, double distanceKm) {
    if (_lat == null || _lng == null) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => _FullScreenQiblaMapPage(
          lat: _lat!,
          lng: _lng!,
          qiblaBearing: qiblaBearing,
          distanceKm: distanceKm,
        ),
      ),
    );
  }

  String _accuracyLabel(bool isAr) {
    final tr = AppLocale.instance.tr;
    switch (_accuracy) {
      case 3:
        return tr('دقة البوصلة: عالية', 'Compass Accuracy: High');
      case 2:
        return tr('دقة البوصلة: متوسطة', 'Compass Accuracy: Medium');
      case 1:
        return tr('دقة البوصلة: منخفضة — يجب المعايرة أولاً', 'Compass Accuracy: Low — Calibration Required');
      case 0:
        return tr('دقة البوصلة غير مستقرة — يجب المعايرة أولاً', 'Compass Accuracy: Unstable — Calibration Required');
      default:
        return tr('لا يوجد مستشعر بوصلة في هذا الجهاز', 'No compass sensor found on this device');
    }
  }

  Widget _buildPermissionGate(BuildContext context, Color accentEmerald) {
    final primaryTxt = AppConstants.textPrimary(context);
    final secondaryTxt = AppConstants.textSecondary(context);
    final tr = AppLocale.instance.tr;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: AppConstants.cardSurface(context),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: AppConstants.borderColor(context)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppConstants.tertiary.withOpacity(0.14),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.location_off_outlined,
                  size: 40,
                  color: AppConstants.tertiary,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                tr('صلاحية الموقع مطلوبة لتشغيل القبلة', 'Location Permission Required for Qibla'),
                textAlign: TextAlign.center,
                style: GoogleFonts.ibmPlexSansArabic(
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                  color: primaryTxt,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                tr(
                  'لن يتم تفعيل بوصلة القبلة دون السماح بالوصول إلى الموقع (GPS) لضمان دقة الاتجاه لموقعك الحالي.',
                  'The Qibla compass and map require GPS location access to compute the accurate direction from your current location.',
                ),
                textAlign: TextAlign.center,
                style: GoogleFonts.ibmPlexSansArabic(
                  fontSize: 13,
                  color: secondaryTxt,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: accentEmerald,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    padding: const EdgeInsets.symmetric(vertical: 13),
                  ),
                  icon: _fetchingGps
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Icon(Icons.my_location),
                  label: Text(
                    tr('السماح بصلاحية الموقع', 'Allow Location Access'),
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  onPressed: _fetchingGps ? null : _refreshGpsLocation,
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: primaryTxt,
                    side: BorderSide(color: AppConstants.borderColor(context)),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                  icon: const Icon(Icons.settings_outlined, size: 18),
                  label: Text(tr('فتح إعدادات التطبيق', 'Open App Settings')),
                  onPressed: _openAppSettings,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildGpsRequiredGate(BuildContext context, Color accentEmerald) {
    final primaryTxt = AppConstants.textPrimary(context);
    final secondaryTxt = AppConstants.textSecondary(context);
    final tr = AppLocale.instance.tr;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: AppConstants.cardSurface(context),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: AppConstants.borderColor(context)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppConstants.activeSurface(context),
                  shape: BoxShape.circle,
                ),
                child: _fetchingGps
                    ? CircularProgressIndicator(strokeWidth: 2.5, color: accentEmerald)
                    : const Icon(
                        Icons.gps_off,
                        size: 38,
                        color: AppConstants.tertiary,
                      ),
              ),
              const SizedBox(height: 16),
              Text(
                _fetchingGps
                    ? tr('جاري تحديد موقعك بدقة...', 'Locating your GPS position...')
                    : tr('تعذر قراءة الموقع من GPS', 'Unable to Read GPS Location'),
                textAlign: TextAlign.center,
                style: GoogleFonts.ibmPlexSansArabic(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: primaryTxt,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                _fetchingGps
                    ? tr('يرجى الانتظار لحظات حتى يتم تحديد إحداثياتك.', 'Please wait a moment while acquiring your coordinates.')
                    : tr('تأكد من تفعيل خدمة الموقع (GPS) على الهاتف ثم اضغط على إعادة المحاولة.', 'Make sure Location Services (GPS) are enabled on your phone, then tap Retry.'),
                textAlign: TextAlign.center,
                style: GoogleFonts.ibmPlexSansArabic(
                  fontSize: 13,
                  color: secondaryTxt,
                  height: 1.5,
                ),
              ),
              if (!_fetchingGps && _gpsAttempted) ...[
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: accentEmerald,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      padding: const EdgeInsets.symmetric(vertical: 13),
                    ),
                    icon: const Icon(Icons.refresh),
                    label: Text(
                      tr('إعادة محاولة تحديد الموقع', 'Retry Location'),
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    onPressed: _refreshGpsLocation,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AppConstants.isDark(context);
    final primaryTxt = AppConstants.textPrimary(context);
    final secondaryTxt = AppConstants.textSecondary(context);
    final accentEmerald = isDark ? const Color(0xFF10B981) : AppConstants.secondary;
    final isAr = AppLocale.instance.isAr;
    final tr = AppLocale.instance.tr;

    Widget bodyContent;
    if (!_permissionChecked || (_fetchingGps && !_hasLocationPermission)) {
      bodyContent = const Center(child: CircularProgressIndicator());
    } else if (!_hasLocationPermission) {
      bodyContent = _buildPermissionGate(context, accentEmerald);
    } else if (!_hasGpsFix) {
      bodyContent = _buildGpsRequiredGate(context, accentEmerald);
    } else {
      final qiblaBearing = QiblaCalculator.bearingToKaaba(_lat!, _lng!);
      final distanceKm = QiblaCalculator.distanceToKaabaKm(_lat!, _lng!);
      final trueHeading = (_magneticHeading + _declinationDeg + 360.0) % 360.0;
      final delta = QiblaCalculator.signedDeltaDegrees(trueHeading, qiblaBearing);
      final isAligned = _canApplyQibla && delta.abs() <= 3.0;

      bodyContent = ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          // 1. Live Interactive Qibla Map & Metrics Card
          Container(
            decoration: BoxDecoration(
              color: AppConstants.cardSurface(context),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppConstants.borderColor(context)),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                SizedBox(
                  height: 210,
                  width: double.infinity,
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: _QiblaMapView(
                          controller: _mapController,
                          lat: _lat!,
                          lng: _lng!,
                          isDark: isDark,
                          accentColor: accentEmerald,
                          onMapReady: () => _mapReady = true,
                        ),
                      ),
                      Positioned(
                        top: 10,
                        right: 10,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: (isDark ? Colors.black : Colors.white).withOpacity(0.78),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: AppConstants.borderColor(context)),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.gps_fixed, size: 13, color: accentEmerald),
                              const SizedBox(width: 5),
                              Text(
                                tr('الموقع الحالي (GPS)', 'Current Location (GPS)'),
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: primaryTxt,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      Positioned(
                        top: 10,
                        left: 10,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: (isDark ? Colors.black : Colors.white).withOpacity(0.78),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: AppConstants.borderColor(context)),
                          ),
                          child: Text(
                            tr('الكعبة المشرفة', 'Al-Kaaba'),
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: isDark ? const Color(0xFFD4AF37) : AppConstants.primary,
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        bottom: 10,
                        right: 10,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _MapOverlayButton(
                              icon: Icons.my_location,
                              tooltip: tr('موقعي على الخريطة', 'My Location'),
                              isDark: isDark,
                              onTap: () {
                                if (_mapReady) {
                                  _mapController.move(LatLng(_lat!, _lng!), 15.0);
                                }
                              },
                            ),
                            const SizedBox(width: 6),
                            _MapOverlayButton(
                              icon: Icons.route,
                              tooltip: tr('إظهار المسار كاملاً', 'Fit Route to Kaaba'),
                              isDark: isDark,
                              onTap: () {
                                if (_mapReady) {
                                  _fitRouteOnMap(_mapController, _lat!, _lng!);
                                }
                              },
                            ),
                            const SizedBox(width: 6),
                            _MapOverlayButton(
                              icon: Icons.fullscreen,
                              tooltip: tr('تكبير الخريطة', 'Expand Map'),
                              isDark: isDark,
                              onTap: () => _openFullscreenMap(qiblaBearing, distanceKm),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Divider(height: 1, color: AppConstants.borderColor(context)),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              isAr
                                  ? '${distanceKm.toStringAsFixed(1)} كم'
                                  : '${distanceKm.toStringAsFixed(1)} km',
                              style: GoogleFonts.ibmPlexSansArabic(
                                fontSize: 17,
                                fontWeight: FontWeight.bold,
                                color: primaryTxt,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              tr('المسافة إلى الكعبة', 'Distance to Kaaba'),
                              style: TextStyle(fontSize: 11, color: secondaryTxt),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        width: 1,
                        height: 32,
                        color: AppConstants.borderColor(context),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _canApplyQibla ? '${qiblaBearing.round()}°' : '--°',
                              style: GoogleFonts.ibmPlexSansArabic(
                                fontSize: 17,
                                fontWeight: FontWeight.bold,
                                color: _canApplyQibla ? accentEmerald : AppConstants.tertiary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              tr('زاوية القبلة من الشمال', 'Qibla Angle from North'),
                              style: TextStyle(fontSize: 11, color: secondaryTxt),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 20),

          // 2. Accuracy Warning Guard OR Live Compass
          if (_hasAccuracyWarning)
            _CalibrationInlineCard(
              hasSensor: _hasSensor,
              accuracyLabel: _accuracyLabel(isAr),
            )
          else ...[
            Center(
              child: Column(
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    decoration: BoxDecoration(
                      color: isAligned
                          ? accentEmerald.withOpacity(0.15)
                          : AppConstants.activeSurface(context),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: isAligned ? accentEmerald : AppConstants.borderColor(context),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          isAligned
                              ? Icons.check_circle
                              : (delta >= 0 ? Icons.turn_right : Icons.turn_left),
                          size: 16,
                          color: isAligned ? accentEmerald : primaryTxt,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          isAligned
                              ? tr('أنت متجه نحو القبلة الآن', 'Facing the Qibla now')
                              : (delta >= 0
                                  ? (isAr
                                      ? 'دُر لليمين ${delta.abs().round()}°'
                                      : 'Turn right ${delta.abs().round()}°')
                                  : (isAr
                                      ? 'دُر لليسار ${delta.abs().round()}°'
                                      : 'Turn left ${delta.abs().round()}°')),
                          style: GoogleFonts.ibmPlexSansArabic(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: isAligned ? accentEmerald : primaryTxt,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  Icon(
                    Icons.arrow_drop_down,
                    size: 32,
                    color: isAligned ? accentEmerald : secondaryTxt,
                  ),
                  SizedBox(
                    width: 290,
                    height: 290,
                    child: CustomPaint(
                      painter: _CompassDialPainter(
                        headingDeg: trueHeading,
                        qiblaBearingDeg: qiblaBearing,
                        isDark: isDark,
                        isAligned: isAligned,
                        isAr: isAr,
                        accentColor: accentEmerald,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 20),

            // 3. Heading & Accuracy Bar
            InkWell(
              onTap: _showCalibrationSheet,
              borderRadius: BorderRadius.circular(14),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: AppConstants.cardSurface(context),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppConstants.borderColor(context)),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.explore_outlined,
                      size: 18,
                      color: accentEmerald,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _accuracyLabel(isAr),
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: primaryTxt,
                            ),
                          ),
                          Text(
                            isAr
                                ? 'اتجاه الهاتف الحالي: ${trueHeading.round()}° • اضغط لعرض طريقة المعايرة'
                                : 'Device heading: ${trueHeading.round()}° • Tap to calibrate',
                            style: TextStyle(fontSize: 11, color: secondaryTxt),
                          ),
                        ],
                      ),
                    ),
                    Icon(Icons.chevron_right, size: 18, color: secondaryTxt),
                  ],
                ),
              ),
            ),
          ],
        ],
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(
          tr('اتجاه القبلة', 'Qibla'),
          style: GoogleFonts.ibmPlexSansArabic(fontWeight: FontWeight.bold, fontSize: 18),
        ),
        centerTitle: true,
        actions: [
          if (_hasLocationPermission)
            IconButton(
              icon: _fetchingGps
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.my_location),
              tooltip: tr('تحديث الموقع عبر GPS', 'Refresh GPS Location'),
              onPressed: _fetchingGps ? null : _refreshGpsLocation,
            ),
          IconButton(
            icon: const Icon(Icons.help_outline),
            tooltip: tr('معايرة البوصلة', 'Calibrate Compass'),
            onPressed: _showCalibrationSheet,
          ),
        ],
      ),
      body: SafeArea(child: bodyContent),
    );
  }
}

class _CalibrationInlineCard extends StatefulWidget {
  final bool hasSensor;
  final String accuracyLabel;

  const _CalibrationInlineCard({
    required this.hasSensor,
    required this.accuracyLabel,
  });

  @override
  State<_CalibrationInlineCard> createState() => _CalibrationInlineCardState();
}

class _CalibrationInlineCardState extends State<_CalibrationInlineCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AppConstants.isDark(context);
    final primaryTxt = AppConstants.textPrimary(context);
    final secondaryTxt = AppConstants.textSecondary(context);
    final accentColor = isDark ? const Color(0xFF10B981) : AppConstants.secondary;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppConstants.cardSurface(context),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppConstants.tertiary.withOpacity(0.6)),
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: AppConstants.tertiary.withOpacity(0.14),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.warning_amber_rounded, size: 16, color: AppConstants.tertiary),
                const SizedBox(width: 6),
                Text(
                  widget.accuracyLabel,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: AppConstants.tertiary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          if (widget.hasSensor) ...[
            SizedBox(
              width: 180,
              height: 150,
              child: AnimatedBuilder(
                animation: _controller,
                builder: (_, __) => CustomPaint(
                  painter: _FigureEightPainter(
                    progress: _controller.value,
                    isDark: isDark,
                    accentColor: accentColor,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              AppLocale.instance.tr(
                'لن يتم عرض اتجاه القبلة أثناء ضعف دقة البوصلة',
                'Qibla direction is paused due to low compass accuracy',
              ),
              textAlign: TextAlign.center,
              style: GoogleFonts.ibmPlexSansArabic(
                fontSize: 14,
                fontWeight: FontWeight.bold,
                color: primaryTxt,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              AppLocale.instance.tr(
                'حرّك هاتفك في الهواء على شكل رقم 8 ثلاث مرات بعيداً عن المعادن حتى ترتفع الدقة تلقائياً.',
                'Move your phone in a figure-8 motion three times away from metal objects until accuracy improves.',
              ),
              textAlign: TextAlign.center,
              style: GoogleFonts.ibmPlexSansArabic(
                fontSize: 12,
                color: secondaryTxt,
                height: 1.5,
              ),
            ),
          ] else ...[
            const Icon(Icons.sensors_off, size: 46, color: AppConstants.tertiary),
            const SizedBox(height: 12),
            Text(
              AppLocale.instance.tr(
                'تعذر تشغيل بوصلة القبلة',
                'Unable to Start Qibla Compass',
              ),
              textAlign: TextAlign.center,
              style: GoogleFonts.ibmPlexSansArabic(
                fontSize: 15,
                fontWeight: FontWeight.bold,
                color: primaryTxt,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              AppLocale.instance.tr(
                'هذا الجهاز لا يدعم مستشعر البوصلة المغناطيسية اللازم لتحديد الاتجاه بدقة.',
                'This device does not support the magnetic compass sensor needed for accurate direction.',
              ),
              textAlign: TextAlign.center,
              style: GoogleFonts.ibmPlexSansArabic(
                fontSize: 12,
                color: secondaryTxt,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _QiblaMapView extends StatelessWidget {
  final MapController controller;
  final double lat;
  final double lng;
  final bool isDark;
  final Color accentColor;
  final EdgeInsets fitPadding;
  final VoidCallback? onMapReady;

  const _QiblaMapView({
    required this.controller,
    required this.lat,
    required this.lng,
    required this.isDark,
    required this.accentColor,
    this.fitPadding = const EdgeInsets.all(38),
    this.onMapReady,
  });

  @override
  Widget build(BuildContext context) {
    final isAr = Directionality.of(context) == TextDirection.rtl;
    final userPoint = LatLng(lat, lng);
    const kaabaPoint = LatLng(QiblaCalculator.kaabaLat, QiblaCalculator.kaabaLng);
    final routePoints = QiblaCalculator.greatCirclePathToKaaba(lat, lng, steps: 48)
        .map((p) => LatLng(p[0], p[1]))
        .toList();
    final bounds = LatLngBounds.fromPoints([userPoint, kaabaPoint]);

    const labelColor = Colors.white;
    const labelHalo = Color(0xCC0A1015);

    Marker mapLabel(double la, double ln, String ar, String en, {bool emphasis = false, double fontSize = 11}) {
      return Marker(
        point: LatLng(la, ln),
        width: 110,
        height: 24,
        child: IgnorePointer(
          child: Center(
            child: Text(
              isAr ? ar : en,
              maxLines: 1,
              overflow: TextOverflow.visible,
              style: TextStyle(
                fontSize: fontSize,
                fontWeight: emphasis ? FontWeight.w800 : FontWeight.w700,
                color: emphasis ? const Color(0xFF6EE7B7) : labelColor,
                letterSpacing: isAr ? 0 : 0.3,
                shadows: const [
                  Shadow(color: labelHalo, blurRadius: 5, offset: Offset(0, 1)),
                  Shadow(color: labelHalo, blurRadius: 2),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return FlutterMap(
      mapController: controller,
      options: MapOptions(
        initialCameraFit: CameraFit.bounds(
          bounds: bounds,
          padding: fitPadding,
          maxZoom: 15.5,
        ),
        minZoom: 2.0,
        maxZoom: 18.0,
        backgroundColor: isDark ? const Color(0xFF0E141A) : const Color(0xFF1E3A4C),
        onMapReady: onMapReady,
      ),
      children: [
        // Free satellite imagery (no API key, no baked-in country labels) so all names are app-controlled.
        TileLayer(
          urlTemplate: 'https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}',
          userAgentPackageName: 'com.moamenmoheb.adhkar_sanctuary',
          maxNativeZoom: 18,
          tileBuilder: isDark
              ? (context, tileWidget, tile) => ColorFiltered(
                    colorFilter: ColorFilter.mode(
                      Colors.black.withOpacity(0.32),
                      BlendMode.darken,
                    ),
                    child: tileWidget,
                  )
              : null,
        ),
        PolylineLayer(
          polylines: [
            Polyline(
              points: routePoints,
              strokeWidth: 7.0,
              color: accentColor.withOpacity(0.28),
            ),
            Polyline(
              points: routePoints,
              strokeWidth: 3.2,
              color: accentColor,
            ),
          ],
        ),
        MarkerLayer(
          markers: [
            mapLabel(31.50, 34.80, 'فلسطين', 'Palestine', emphasis: true, fontSize: 12),
            mapLabel(31.7683, 35.2137, 'القدس الشريف', 'Al-Quds', fontSize: 10),
            mapLabel(24.4672, 39.6112, 'المدينة المنورة', 'Madinah', fontSize: 10.5),
            mapLabel(21.15, 39.8262, 'مكة المكرمة', 'Makkah', emphasis: true, fontSize: 11),
            mapLabel(30.0444, 31.2357, 'القاهرة', 'Cairo', fontSize: 10),
            mapLabel(26.80, 30.00, 'مصر', 'Egypt', fontSize: 11.5),
            mapLabel(31.10, 36.60, 'الأردن', 'Jordan', fontSize: 10.5),
            mapLabel(33.85, 35.86, 'لبنان', 'Lebanon', fontSize: 9.5),
            mapLabel(35.00, 38.50, 'سوريا', 'Syria', fontSize: 10.5),
            mapLabel(24.20, 44.50, 'السعودية', 'Saudi Arabia', fontSize: 11.5),
            Marker(
              point: kaabaPoint,
              width: 34,
              height: 34,
              child: Container(
                decoration: BoxDecoration(
                  color: const Color(0xFF14161B),
                  borderRadius: BorderRadius.circular(7),
                  border: Border.all(color: const Color(0xFFD4AF37), width: 2),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFFD4AF37).withOpacity(0.45),
                      blurRadius: 8,
                    ),
                  ],
                ),
                child: Align(
                  alignment: const Alignment(0, -0.35),
                  child: Container(
                    height: 3.5,
                    color: const Color(0xFFD4AF37),
                  ),
                ),
              ),
            ),
            Marker(
              point: userPoint,
              width: 26,
              height: 26,
              child: Container(
                decoration: BoxDecoration(
                  color: accentColor.withOpacity(0.28),
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: Container(
                    width: 13,
                    height: 13,
                    decoration: BoxDecoration(
                      color: accentColor,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 2.2),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _MapOverlayButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final bool isDark;
  final VoidCallback onTap;

  const _MapOverlayButton({
    required this.icon,
    required this.tooltip,
    required this.isDark,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: (isDark ? Colors.black : Colors.white).withOpacity(0.8),
      shape: CircleBorder(
        side: BorderSide(color: AppConstants.borderColor(context)),
      ),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Tooltip(
          message: tooltip,
          child: Padding(
            padding: const EdgeInsets.all(7),
            child: Icon(
              icon,
              size: 17,
              color: AppConstants.textPrimary(context),
            ),
          ),
        ),
      ),
    );
  }
}

class _FullScreenQiblaMapPage extends StatefulWidget {
  final double lat;
  final double lng;
  final double qiblaBearing;
  final double distanceKm;

  const _FullScreenQiblaMapPage({
    required this.lat,
    required this.lng,
    required this.qiblaBearing,
    required this.distanceKm,
  });

  @override
  State<_FullScreenQiblaMapPage> createState() => _FullScreenQiblaMapPageState();
}

class _FullScreenQiblaMapPageState extends State<_FullScreenQiblaMapPage> {
  final MapController _controller = MapController();
  bool _ready = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _fitRoute() {
    if (!_ready) return;
    final bounds = LatLngBounds.fromPoints([
      LatLng(widget.lat, widget.lng),
      const LatLng(QiblaCalculator.kaabaLat, QiblaCalculator.kaabaLng),
    ]);
    _controller.fitCamera(
      CameraFit.bounds(
        bounds: bounds,
        padding: const EdgeInsets.all(56),
        maxZoom: 15.5,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AppConstants.isDark(context);
    final isAr = AppLocale.instance.isAr;
    final tr = AppLocale.instance.tr;
    final accentEmerald = isDark ? const Color(0xFF10B981) : AppConstants.secondary;
    final primaryTxt = AppConstants.textPrimary(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          tr('خريطة القبلة', 'Qibla Map'),
          style: GoogleFonts.ibmPlexSansArabic(fontWeight: FontWeight.bold, fontSize: 18),
        ),
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.my_location),
            tooltip: tr('موقعي على الخريطة', 'My Location'),
            onPressed: () {
              if (_ready) {
                _controller.move(LatLng(widget.lat, widget.lng), 15.5);
              }
            },
          ),
          IconButton(
            icon: const Icon(Icons.mosque_outlined),
            tooltip: tr('الكعبة المشرفة', 'Al-Kaaba'),
            onPressed: () {
              if (_ready) {
                _controller.move(
                  const LatLng(QiblaCalculator.kaabaLat, QiblaCalculator.kaabaLng),
                  15.5,
                );
              }
            },
          ),
          IconButton(
            icon: const Icon(Icons.route),
            tooltip: tr('إظهار المسار كاملاً', 'Fit Route to Kaaba'),
            onPressed: _fitRoute,
          ),
        ],
      ),
      body: Stack(
        children: [
          _QiblaMapView(
            controller: _controller,
            lat: widget.lat,
            lng: widget.lng,
            isDark: isDark,
            accentColor: accentEmerald,
            fitPadding: const EdgeInsets.all(56),
            onMapReady: () => _ready = true,
          ),
          Positioned(
            left: 16,
            right: 16,
            bottom: 20,
            child: SafeArea(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  color: AppConstants.cardSurface(context).withOpacity(0.94),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: AppConstants.borderColor(context)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          isAr
                              ? '${widget.distanceKm.toStringAsFixed(1)} كم'
                              : '${widget.distanceKm.toStringAsFixed(1)} km',
                          style: GoogleFonts.ibmPlexSansArabic(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: primaryTxt,
                          ),
                        ),
                        Text(
                          tr('المسافة إلى الكعبة', 'Distance to Kaaba'),
                          style: TextStyle(fontSize: 11, color: AppConstants.textSecondary(context)),
                        ),
                      ],
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '${widget.qiblaBearing.round()}°',
                          style: GoogleFonts.ibmPlexSansArabic(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: accentEmerald,
                          ),
                        ),
                        Text(
                          tr('زاوية القبلة من الشمال', 'Qibla Angle from North'),
                          style: TextStyle(fontSize: 11, color: AppConstants.textSecondary(context)),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CompassDialPainter extends CustomPainter {
  final double headingDeg;
  final double qiblaBearingDeg;
  final bool isDark;
  final bool isAligned;
  final bool isAr;
  final Color accentColor;

  _CompassDialPainter({
    required this.headingDeg,
    required this.qiblaBearingDeg,
    required this.isDark,
    required this.isAligned,
    required this.isAr,
    required this.accentColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width * 0.44;

    if (isAligned) {
      canvas.drawCircle(
        center,
        radius + 10,
        Paint()
          ..color = accentColor.withOpacity(0.18)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 6,
      );
    }

    canvas.drawCircle(
      center,
      radius,
      Paint()..color = isDark ? const Color(0xFF1C222B) : Colors.white,
    );
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = isAligned
            ? accentColor
            : (isDark ? Colors.white.withOpacity(0.14) : Colors.black.withOpacity(0.1))
        ..style = PaintingStyle.stroke
        ..strokeWidth = isAligned ? 2.5 : 1.5,
    );

    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(-headingDeg * math.pi / 180.0);

    for (int deg = 0; deg < 360; deg += 5) {
      final isMajor = deg % 30 == 0;
      final isNorth = deg == 0;
      final rad = (deg - 90) * math.pi / 180.0;
      final outerR = radius - 6;
      final innerR = isMajor ? radius - 16 : radius - 11;

      final p1 = Offset(math.cos(rad) * innerR, math.sin(rad) * innerR);
      final p2 = Offset(math.cos(rad) * outerR, math.sin(rad) * outerR);

      canvas.drawLine(
        p1,
        p2,
        Paint()
          ..color = isNorth
              ? accentColor
              : (isDark
                  ? Colors.white.withOpacity(isMajor ? 0.55 : 0.2)
                  : Colors.black.withOpacity(isMajor ? 0.45 : 0.15))
          ..strokeWidth = isMajor ? 2.0 : 1.0
          ..strokeCap = StrokeCap.round,
      );
    }

    final cardinals = isAr
        ? const {0: 'ش', 90: 'ق', 180: 'ج', 270: 'غ'}
        : const {0: 'N', 90: 'E', 180: 'S', 270: 'W'};
    for (final entry in cardinals.entries) {
      final rad = (entry.key - 90) * math.pi / 180.0;
      final labelR = radius - 32;
      final pos = Offset(math.cos(rad) * labelR, math.sin(rad) * labelR);

      final tp = TextPainter(
        text: TextSpan(
          text: entry.value,
          style: TextStyle(
            fontSize: entry.key == 0 ? 15 : 13,
            fontWeight: FontWeight.bold,
            color: entry.key == 0
                ? accentColor
                : (isDark ? const Color(0xFFD1D5DB) : const Color(0xFF374151)),
          ),
        ),
        textDirection: isAr ? TextDirection.rtl : TextDirection.ltr,
      )..layout();

      canvas.save();
      canvas.translate(pos.dx, pos.dy);
      canvas.rotate(headingDeg * math.pi / 180.0);
      tp.paint(canvas, Offset(-tp.width / 2, -tp.height / 2));
      canvas.restore();
    }

    canvas.save();
    canvas.rotate(qiblaBearingDeg * math.pi / 180.0);

    final tailPath = Path()
      ..moveTo(0, radius * 0.42)
      ..lineTo(-6, 0)
      ..lineTo(6, 0)
      ..close();
    canvas.drawPath(
      tailPath,
      Paint()..color = isDark ? Colors.white.withOpacity(0.18) : Colors.black.withOpacity(0.14),
    );

    final needlePath = Path()
      ..moveTo(0, -(radius * 0.56))
      ..lineTo(-8, 0)
      ..lineTo(8, 0)
      ..close();
    canvas.drawPath(needlePath, Paint()..color = accentColor);

    final kaabaCenter = Offset(0, -(radius - 22));
    const kSize = 24.0;
    final kaabaRect = Rect.fromCenter(center: kaabaCenter, width: kSize, height: kSize);
    canvas.drawRRect(
      RRect.fromRectAndRadius(kaabaRect, const Radius.circular(4)),
      Paint()..color = const Color(0xFF14161B),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(kaabaRect, const Radius.circular(4)),
      Paint()
        ..color = const Color(0xFFD4AF37)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );
    canvas.drawRect(
      Rect.fromLTWH(kaabaRect.left + 1, kaabaRect.top + 5, kaabaRect.width - 2, 3.2),
      Paint()..color = const Color(0xFFD4AF37),
    );

    canvas.restore();

    canvas.drawCircle(
      Offset.zero,
      10,
      Paint()..color = isDark ? const Color(0xFF2D333B) : const Color(0xFFE5E7EB),
    );
    canvas.drawCircle(Offset.zero, 5, Paint()..color = accentColor);

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _CompassDialPainter oldDelegate) =>
      oldDelegate.headingDeg != headingDeg ||
      oldDelegate.qiblaBearingDeg != qiblaBearingDeg ||
      oldDelegate.isDark != isDark ||
      oldDelegate.isAligned != isAligned ||
      oldDelegate.isAr != isAr ||
      oldDelegate.accentColor != accentColor;
}

class _CalibrationSheet extends StatefulWidget {
  const _CalibrationSheet();

  @override
  State<_CalibrationSheet> createState() => _CalibrationSheetState();
}

class _CalibrationSheetState extends State<_CalibrationSheet>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AppConstants.isDark(context);
    final primaryTxt = AppConstants.textPrimary(context);
    final secondaryTxt = AppConstants.textSecondary(context);
    final accentColor = isDark ? const Color(0xFF10B981) : AppConstants.secondary;
    final tr = AppLocale.instance.tr;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  tr('معايرة البوصلة', 'Calibrate Compass'),
                  style: GoogleFonts.ibmPlexSansArabic(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: primaryTxt,
                  ),
                ),
                IconButton(
                  icon: Icon(Icons.close, color: secondaryTxt),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: 170,
              height: 150,
              child: AnimatedBuilder(
                animation: _controller,
                builder: (_, __) => CustomPaint(
                  painter: _FigureEightPainter(
                    progress: _controller.value,
                    isDark: isDark,
                    accentColor: accentColor,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              tr(
                'حرّك هاتفك في الهواء على شكل رقم 8 ثلاث مرات للوصول إلى أعلى دقة للبوصلة',
                'Move your phone in a figure-8 motion three times for maximum compass accuracy',
              ),
              textAlign: TextAlign.center,
              style: GoogleFonts.ibmPlexSansArabic(
                fontSize: 13,
                color: primaryTxt,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: accentColor,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
                onPressed: () => Navigator.pop(context),
                child: Text(tr('إغلاق', 'Close'), style: const TextStyle(fontWeight: FontWeight.bold)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FigureEightPainter extends CustomPainter {
  final double progress;
  final bool isDark;
  final Color accentColor;

  _FigureEightPainter({
    required this.progress,
    required this.isDark,
    required this.accentColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    final r = size.height * 0.44;

    for (int i = 0; i < 36; i++) {
      final a = (i * 10) * math.pi / 180.0;
      final p1 = Offset(cx + math.cos(a) * (r - 5), cy + math.sin(a) * (r - 5));
      final p2 = Offset(cx + math.cos(a) * r, cy + math.sin(a) * r);
      canvas.drawLine(
        p1,
        p2,
        Paint()
          ..color = (isDark ? Colors.white : Colors.black).withOpacity(0.22)
          ..strokeWidth = 1.4,
      );
    }

    final loopPath = Path();
    const aScale = 44.0;
    for (int step = 0; step <= 80; step++) {
      final t = (step / 80.0) * 2.0 * math.pi;
      final denom = 1.0 + math.sin(t) * math.sin(t);
      final x = cx + (aScale * math.cos(t)) / denom;
      final y = cy + (aScale * math.sin(t) * math.cos(t) * 1.15) / denom;
      if (step == 0) {
        loopPath.moveTo(x, y);
      } else {
        loopPath.lineTo(x, y);
      }
    }
    loopPath.close();

    canvas.drawPath(
      loopPath,
      Paint()
        ..color = (isDark ? Colors.white : Colors.black).withOpacity(0.25)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 10
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    final t = progress * 2.0 * math.pi;
    final denom = 1.0 + math.sin(t) * math.sin(t);
    final px = cx + (aScale * math.cos(t)) / denom;
    final py = cy + (aScale * math.sin(t) * math.cos(t) * 1.15) / denom;

    canvas.save();
    canvas.translate(px, py);
    canvas.rotate(0.45 * math.sin(t));
    final phoneRect = Rect.fromCenter(center: Offset.zero, width: 16, height: 26);
    canvas.drawRRect(
      RRect.fromRectAndRadius(phoneRect, const Radius.circular(3.5)),
      Paint()..color = accentColor,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(phoneRect.deflate(2.5), const Radius.circular(2)),
      Paint()..color = isDark ? const Color(0xFF161B22) : Colors.white,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _FigureEightPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.isDark != isDark;
}
