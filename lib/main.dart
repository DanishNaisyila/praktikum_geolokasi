import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' as latlong;
import 'package:geolocator/geolocator.dart';
import 'package:geocoding/geocoding.dart';
import 'catatan_model.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});
  @override
  Widget build(BuildContext context) {
    // Menjalankan halaman MapScreen sebagai halaman awal aplikasi
    return MaterialApp(home: const MapScreen());
  }
}

class MapScreen extends StatefulWidget {
  const MapScreen({super.key});
  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  // Menyimpan semua catatan yang berisi informasi marker
  final List<CatatanModel> _savedNotes = [];

  // Controller yang digunakan untuk mengatur posisi peta (zoom, geser)
  final MapController _mapController = MapController();

  @override
  void initState() {
    super.initState();
    // Ketika aplikasi dibuka, data catatan sebelumnya akan dimuat
    _loadData();
  }

  // Menyimpan catatan marker ke penyimpanan lokal (SharedPreferences)
  Future<void> _saveData() async {
    SharedPreferences prefs = await SharedPreferences.getInstance();

    // Mengubah setiap catatan menjadi format JSON string
    List<String> encoded = _savedNotes.map((n) {
      return jsonEncode({
        "lat": n.position.latitude,
        "lng": n.position.longitude,
        "note": n.note,
        "address": n.address,
      });
    }).toList();

    // Menyimpan list JSON tersebut dengan key 'Catatan'
    prefs.setStringList('Catatan', encoded);
  }

  // Mengambil data catatan yang disimpan sebelumnya
  Future<void> _loadData() async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    List<String>? loaded = prefs.getStringList('Catatan');

    // Jika belum ada data tersimpan, hentikan fungsi
    if (loaded == null) return;

    setState(() {
      _savedNotes.clear();

      // Mengubah kembali data JSON menjadi objek CatatanModel
      for (String item in loaded) {
        Map<String, dynamic> data = jsonDecode(item);
        _savedNotes.add(
          CatatanModel(
            position: latlong.LatLng(data["lat"], data["lng"]),
            note: data["note"],
            address: data["address"],
          ),
        );
      }
    });
  }

  // Mengambil lokasi pengguna dan menggeser peta ke titik koordinat tersebut
  Future<void> _findMyLocation() async {
    // Mengecek apakah GPS aktif
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) return;

    // Mengecek dan meminta izin akses lokasi jika belum diberikan
    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) return;
    }

    // Mengambil koordinat GPS pengguna
    Position position = await Geolocator.getCurrentPosition();

    // Memindahkan tampilan peta ke posisi pengguna
    _mapController.move(
      latlong.LatLng(position.latitude, position.longitude),
      15.0,
    );
  }

  // Menambahkan marker baru ketika pengguna melakukan long press pada peta
  void _handleLongPress(TapPosition _, latlong.LatLng point) async {
    // Mengubah koordinat menjadi alamat (reverse geocoding)
    List<Placemark> placemarks =
        await placemarkFromCoordinates(point.latitude, point.longitude);

    // Mengambil nama jalan, atau menampilkan teks default jika tidak tersedia
    String address = placemarks.first.street ?? "Alamat tidak dikenal";

    // Menampilkan dialog agar user memilih kategori marker
    String? kategori = await showDialog(
      context: context,
      builder: (context) {
        return SimpleDialog(
          title: const Text("Pilih Kategori"),
          children: [
            SimpleDialogOption(
              child: const Text("Rumah"),
              onPressed: () => Navigator.pop(context, "Rumah"),
            ),
            SimpleDialogOption(
              child: const Text("Toko"),
              onPressed: () => Navigator.pop(context, "Toko"),
            ),
            SimpleDialogOption(
              child: const Text("Kantor"),
              onPressed: () => Navigator.pop(context, "Kantor"),
            ),
          ],
        );
      },
    );

    // Jika user tidak memilih kategori apa pun
    if (kategori == null) return;

    // Menambahkan catatan baru ke list marker
    setState(() {
      _savedNotes.add(
        CatatanModel(
          position: point,
          note: kategori,
          address: address,
        ),
      );
    });

    // Menyimpan perubahan ke dalam penyimpanan lokal
    _saveData();
  }

  // Mengambil ikon sesuai kategori yang dipilih
  IconData _getIcon(String note) {
    if (note == "Rumah") return Icons.home;
    if (note == "Toko") return Icons.store;
    if (note == "Kantor") return Icons.apartment;
    return Icons.location_on;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Geo-Catatan")),

      body: FlutterMap(
        mapController: _mapController,
        options: MapOptions(
          // Posisi awal peta ditampilkan di wilayah Jakarta
          initialCenter: const latlong.LatLng(-6.2, 106.8),
          initialZoom: 13.0,
          // Menangkap long press untuk membuat marker baru
          onLongPress: _handleLongPress,
        ),
        children: [
          // Layer dasar peta menggunakan OpenStreetMap
          TileLayer(
            urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
          ),

          // Layer untuk menampilkan semua marker yang ada
          MarkerLayer(
            markers: _savedNotes.map((n) {
              return Marker(
                point: n.position,
                child: GestureDetector(
                  // Ketika marker ditekan, tampilkan dialog hapus
                  onTap: () {
                    showDialog(
                      context: context,
                      builder: (context) {
                        return AlertDialog(
                          title: const Text("Hapus Marker?"),
                          content: Text("${n.address}\nKategori: ${n.note}"),
                          actions: [
                            TextButton(
                              child: const Text(
                                "Hapus",
                                style: TextStyle(color: Colors.red),
                              ),
                              onPressed: () {
                                // Menghapus marker dari list
                                setState(() {
                                  _savedNotes.remove(n);
                                });

                                // Menyimpan pembaruan data
                                _saveData();
                                Navigator.pop(context);
                              },
                            ),
                          ],
                        );
                      },
                    );
                  },

                  // Ikon marker berdasarkan kategori
                  child: Icon(
                    _getIcon(n.note),
                    color: Colors.deepPurple,
                    size: 35.0,
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),

      // Tombol untuk memindahkan peta ke lokasi pengguna
      floatingActionButton: FloatingActionButton(
        onPressed: _findMyLocation,
        child: const Icon(Icons.my_location),
      ),
    );
  }
}
