import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart' as p;

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  // Inisialisasi database untuk Chrome
  if (kIsWeb) {
    databaseFactory = databaseFactoryFfiWeb;
  }

  runApp(const MyApp());
}

// =====================================
// 1. DATABASE SQLITE
// =====================================

class DatabaseHelper {
  static final DatabaseHelper instance = DatabaseHelper._init();

  static Database? _database;

  DatabaseHelper._init();

  Future<Database> get database async {
    if (_database != null) return _database!;

    _database = await _initDB('prioritas_tugas.db');
    return _database!;
  }

  Future<Database> _initDB(String fileName) async {
    final pathDB = kIsWeb ? fileName : p.join('database', fileName);

    return await openDatabase(
      pathDB,
      version: 1,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE tugas (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            nama_tugas TEXT NOT NULL,
            sisa_hari INTEGER NOT NULL,
            prioritas TEXT NOT NULL
          )
        ''');
      },
    );
  }

  // Menambahkan tugas
  Future<int> insertTask(Map<String, dynamic> data) async {
    final db = await database;
    return await db.insert('tugas', data);
  }

  // Mengambil semua tugas
  Future<List> getTasks() async {
    final db = await database;
    return await db.query(
      'tugas',
      orderBy: 'id DESC',
    );
  }

  // Menghapus tugas
  Future<int> deleteTask(int id) async {
    final db = await database;
    return await db.delete(
      'tugas',
      where: 'id = ?',
      whereArgs: [id],
    );
  }
}

// =====================================
// 2. MENENTUKAN PRIORITAS TUGAS
// =====================================

int hitungSisaHari(DateTime tanggalTenggat) {
  final sekarang = DateTime.now();
  final hariIni = DateTime(sekarang.year, sekarang.month, sekarang.day);
  final target = DateTime(
    tanggalTenggat.year,
    tanggalTenggat.month,
    tanggalTenggat.day,
  );
  return target.difference(hariIni).inDays;
}

String hitungPrioritas(int sisaHari) {
  if (sisaHari < 0) {
    return 'Tenggat sudah lewat';
  } else if (sisaHari <= 2) {
    return 'Prioritas tinggi';
  } else if (sisaHari <= 5) {
    return 'Prioritas sedang';
  } else {
    return 'Prioritas rendah';
  }
}

// =====================================
// 3. APLIKASI UTAMA
// =====================================

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Prioritas Tugas Kuliah',
      theme: ThemeData(
        primarySwatch: Colors.blue,
        scaffoldBackgroundColor: Colors.grey[100],
      ),
      home: const HomePage(),
    );
  }
}

// =====================================
// 4. HALAMAN UTAMA
// =====================================

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final TextEditingController namaController =
      TextEditingController();

  final TextEditingController hariController =
      TextEditingController();

  DateTime? tanggalDipilih;
  List daftarTugas = [];

  @override
  void initState() {
    super.initState();
    loadTasks();
  }

  // Memuat data dari database
  Future<void> pilihTanggalTenggat() async {
    final sekarang = DateTime.now();
    final initialDate = tanggalDipilih ?? sekarang;

    final picked = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: DateTime(sekarang.year - 1),
      lastDate: DateTime(sekarang.year + 5),
    );

    if (picked != null) {
      final selisihHari = hitungSisaHari(picked);
      setState(() {
        tanggalDipilih = picked;
        hariController.text = selisihHari.toString();
      });
    }
  }

  // Memuat data dari database
  Future<void> loadTasks() async {
    try {
      final data = await DatabaseHelper.instance.getTasks();

      if (!mounted) return;

      setState(() {
        daftarTugas = data;
      });
    } catch (e) {
      debugPrint('Error mengambil data: $e');
    }
  }

  // Menambahkan tugas ke database
  Future<void> tambahTugas() async {
    String nama = namaController.text.trim();
    int? sisaHari = int.tryParse(hariController.text.trim());

    if (nama.isEmpty || sisaHari == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Nama tugas dan tanggal tenggat harus diisi dengan benar!',
          ),
        ),
      );
      return;
    }

    try {
      String prioritas = hitungPrioritas(sisaHari);

      int hasil = await DatabaseHelper.instance.insertTask({
        'nama_tugas': nama,
        'sisa_hari': sisaHari,
        'prioritas': prioritas,
      });

      debugPrint('Berhasil disimpan. ID: $hasil');

      await loadTasks();

      namaController.clear();
      hariController.clear();
      setState(() {
        tanggalDipilih = null;
      });

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Tugas berhasil disimpan!'),
          backgroundColor: Colors.green,
        ),
      );
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal menyimpan: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  // Menghapus tugas
  Future<void> hapusTugas(int id) async {
    try {
      await DatabaseHelper.instance.deleteTask(id);
      await loadTasks();
    } catch (e) {
      debugPrint('Gagal menghapus: $e');
    }
  }

  @override
  void dispose() {
    namaController.dispose();
    hariController.dispose();
    super.dispose();
  }

  // Warna berdasarkan prioritas
  Color warnaPrioritas(String prioritas) {
    if (prioritas == 'Prioritas tinggi') {
      return Colors.red;
    } else if (prioritas == 'Prioritas sedang') {
      return Colors.orange;
    } else if (prioritas == 'Tenggat sudah lewat') {
      return Colors.grey;
    } else {
      return Colors.green;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Prioritas Tugas Kuliah',
          style: TextStyle(color: Colors.white),
        ),
        backgroundColor: Colors.blue,
        centerTitle: true,
      ),

      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),

        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [

            const Text(
              'Tambah Tugas',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
            ),

            const SizedBox(height: 15),

            TextField(
              controller: namaController,
              decoration: const InputDecoration(
                labelText: 'Nama tugas',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.book),
              ),
            ),

            const SizedBox(height: 12),

            TextField(
              controller: hariController,
              readOnly: true,
              onTap: pilihTanggalTenggat,
              decoration: InputDecoration(
                labelText: tanggalDipilih == null
                    ? 'Pilih tanggal tenggat'
                    : 'Tenggat: ${tanggalDipilih!.day}/${tanggalDipilih!.month}/${tanggalDipilih!.year} (Sisa ${hariController.text} hari)',
                border: const OutlineInputBorder(),
                prefixIcon: const Icon(Icons.calendar_today),
              ),
            ),

            const SizedBox(height: 15),

            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: tambahTugas,
                icon: const Icon(Icons.save),
                label: const Text('Simpan Tugas'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.blue,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.all(15),
                ),
              ),
            ),

            const SizedBox(height: 25),

            const Text(
              'Daftar Tugas',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
            ),

            const SizedBox(height: 10),

            if (daftarTugas.isEmpty)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(25),
                  child: Text(
                    'Belum ada tugas yang disimpan.',
                    style: TextStyle(color: Colors.grey),
                  ),
                ),
              ),

            ...daftarTugas.map((tugas) {
              String prioritas = tugas['prioritas'];

              return Card(
                margin: const EdgeInsets.only(bottom: 12),
                elevation: 2,

                child: ListTile(
                  leading: const Icon(
                    Icons.assignment,
                    color: Colors.blue,
                    size: 35,
                  ),

                  title: Text(
                    tugas['nama_tugas'],
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                    ),
                  ),

                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 5),

                      Text(
                        'Sisa hari: ${tugas['sisa_hari']} hari',
                      ),

                      Text(
                        'Prioritas: $prioritas',
                        style: TextStyle(
                          color: warnaPrioritas(prioritas),
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),

                  trailing: IconButton(
                    icon: const Icon(
                      Icons.delete,
                      color: Colors.red,
                    ),
                    onPressed: () {
                      hapusTugas(tugas['id'] as int);
                    },
                  ),
                ),
              );
            }),
          ],
        ),
      ),
    );
  }
}