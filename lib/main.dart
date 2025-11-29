import 'dart:convert';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:geolocator/geolocator.dart';
import 'package:geocoding/geocoding.dart' as gc;
import 'package:http/http.dart' as http;

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Lokasi Saya',
      theme: ThemeData(
        colorSchemeSeed: const Color(0xFF1A237E),
        useMaterial3: true,
        textTheme: GoogleFonts.poppinsTextTheme(
          Theme.of(context).textTheme,
        ),
      ),
      home: const GeolocationScreen(),
    );
  }
}

class GeolocationScreen extends StatefulWidget {
  const GeolocationScreen({super.key});

  @override
  State<GeolocationScreen> createState() => _GeolocationScreenState();
}

class _GeolocationScreenState extends State<GeolocationScreen> {
  String? _kecamatan;
  String? _kota;
  double? _lat;
  double? _lng;
  bool _isLoading = false;
  String? _errorMessage;

  Future<void> _reverseGeocode(double lat, double lng) async {
    try {
      if (kIsWeb) {
        // WEB: gunakan OpenStreetMap Nominatim (tanpa API key)
        final uri = Uri.parse(
          'https://nominatim.openstreetmap.org/reverse'
              '?format=jsonv2&lat=$lat&lon=$lng&accept-language=id',
        );
        final resp = await http.get(
          uri,
          headers: {
            // Nominatim menyarankan User-Agent yang jelas
            'User-Agent': 'lokasi-saya-app/1.0 (flutter-web)',
            'Referer': 'https://localhost/',
          },
        );

        if (resp.statusCode == 200) {
          final data = json.decode(resp.body) as Map<String, dynamic>;
          final addr = (data['address'] ?? {}) as Map<String, dynamic>;

          // --- KECAMATAN / KELURAHAN (ambil yang paling spesifik yang ada) ---
          final kec = addr['subdistrict'] ??
              addr['district'] ??
              addr['city_district'] ??
              addr['township'] ??
              addr['suburb'] ??
              addr['village'] ??
              addr['hamlet'] ??
              addr['neighbourhood'];

          // --- KOTA / KABUPATEN (fallback ke state bila perlu) ---
          final kota = addr['city'] ??
              addr['town'] ??
              addr['municipality'] ??
              addr['county'] ??
              addr['state'];

          setState(() {
            _kecamatan = (kec?.toString().isNotEmpty ?? false) ? '$kec' : null;
            _kota = (kota?.toString().isNotEmpty ?? false) ? '$kota' : null;
          });
        } else {
          setState(() {
            _kecamatan = null;
            _kota = null;
          });
        }
      } else {
        // ANDROID/iOS: paket geocoding bawaan platform
        final placemarks = await gc.placemarkFromCoordinates(
          lat,
          lng,
          localeIdentifier: 'id_ID',
        );
        if (placemarks.isNotEmpty) {
          final p = placemarks.first;
          setState(() {
            _kecamatan = (p.subLocality?.isNotEmpty ?? false)
                ? p.subLocality
                : p.locality; // fallback
            _kota = (p.subAdministrativeArea?.isNotEmpty ?? false)
                ? p.subAdministrativeArea
                : p.administrativeArea; // fallback
          });
        } else {
          setState(() {
            _kecamatan = null;
            _kota = null;
          });
        }
      }
    } catch (_) {
      setState(() {
        _kecamatan = null;
        _kota = null;
      });
    }
  }

  Future<void> _getLocation() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _kecamatan = null;
      _kota = null;
      _lat = null;
      _lng = null;
    });

    try {
      // 1) Cek layanan (mobile). Di web dianggap ok.
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled && !kIsWeb) {
        throw Exception('Layanan lokasi tidak aktif. Mohon aktifkan GPS.');
      }

      // 2) Izin lokasi
      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          throw Exception('Izin lokasi ditolak oleh pengguna.');
        }
      }
      if (permission == LocationPermission.deniedForever) {
        throw Exception(
          'Izin lokasi ditolak permanen. Ubah di pengaturan aplikasi.',
        );
      }

      // 3) Ambil posisi
      final pos = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      );

      setState(() {
        _lat = pos.latitude;
        _lng = pos.longitude;
      });

      // 4) Reverse geocoding
      await _reverseGeocode(pos.latitude, pos.longitude);
    } catch (e) {
      setState(() {
        _errorMessage = e.toString().replaceFirst('Exception: ', '');
      });
    } finally {
      setState(() {
        _isLoading = false;
      });
    }
  }

  Widget _buildResultCard() {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_errorMessage != null) {
      return Text(
        _errorMessage!,
        textAlign: TextAlign.center,
        style: const TextStyle(color: Colors.red),
      );
    }
    if (_lat == null || _lng == null) {
      return const Text(
        'Tekan tombol untuk menampilkan lokasi.',
        textAlign: TextAlign.center,
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Koordinat:', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 6),
        SelectableText(
          'Lat: ${_lat!.toStringAsFixed(6)}, Lng: ${_lng!.toStringAsFixed(6)}',
        ),
        const SizedBox(height: 16),
        Text('Alamat (jika tersedia):',
            style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 6),
        Text(
          'Kelurahan/Kecamatan: ${_kecamatan ?? '-'}',
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 10),
        Text(
          'Kota: ${_kota ?? '-'}',
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        if (kIsWeb) ...[
          const SizedBox(height: 16),
          const Text(
            'Catatan Web: jalankan di HTTPS atau localhost agar izin lokasi muncul.',
            style: TextStyle(fontSize: 12, fontStyle: FontStyle.italic),
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Lokasi Saya'),
        backgroundColor: const Color(0xFF1A237E),
        foregroundColor: Colors.white,
      ),
      body: Padding(
        padding: const EdgeInsets.all(12.0),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Card(
                  elevation: 3,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: 28.0,
                      horizontal: 16.0,
                    ),
                    child: _buildResultCard(),
                  ),
                ),
                const SizedBox(height: 28),
                FilledButton.icon(
                  onPressed: _isLoading ? null : _getLocation,
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF1A237E),
                    padding: const EdgeInsets.symmetric(
                      vertical: 16.0,
                      horizontal: 20,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12.0),
                    ),
                  ),
                  icon: const Icon(Icons.my_location, color: Colors.white),
                  label: const Text(
                    'TAMPILKAN LOKASI SAAT INI',
                    style: TextStyle(fontSize: 16, color: Colors.white),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
