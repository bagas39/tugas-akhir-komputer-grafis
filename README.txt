THE LOST ISLAND — PANDUAN PROYEK FINAL KOMPUTER GRAFIS

1. IDENTITAS PROYEK DAN TIM

Judul Gim: The Lost Island
Genre dan Platform: 3D Exploration Action-Adventure (PC Windows, Single-Player, Offline)
Mata Kuliah: Komputer Grafis
Dosen Pengampu: Agi Putra Kharisma, S.T., M.T.
Tahun Ajaran: Semester Ganjil 2026/2027
Institusi: Fakultas Ilmu Komputer, Universitas Brawijaya
Nama Tim: Aku Suka Embegeh

Anggota Tim:
- Muhammad Ghazy Humaidi (NIM: 245150200111071)
- Alif Kusuma Fauzan (NIM: 245150201111051)
- Auliya Rahman Arianto (NIM: 245150207111093)
- Alkhwarizmi Widya Bagaskara (NIM: 245150200111068)

Engine: Godot Engine 4.7.2 Standard (GDScript, renderer gl_compatibility)
Commit Sumber: d169423 (branch feat/credits-screen)
Tanggal Build: 2 Desember 2026


2. STRUKTUR ISI PAKET PROYEK FINAL

Folder paket final ini berisi tiga komponen utama sesuai ketentuan tugas:

1. README.txt
Dokumen panduan penggunaan aplikasi, cara membuka project sumber, daftar kontrol permainan, ringkasan teknik komputer grafis yang diterapkan, dan kredit aset.

2. The-Lost-Island-Source-Code-and-Assets.zip
Arsip lengkap project Godot berisi source code GDScript, scene (.tscn), 16 custom shader (.gdshader), aset 3D, audio, font, UI, ikon, konfigurasi import/export, dan dokumentasi proyek. Arsip dibuat langsung dari commit d169423 tanpa menyertakan folder cache (.godot/), cache Git (.git/), maupun file mentah Mixamo.
- Ukuran file: 122.012.001 byte (sekitar 116,36 MB)
- SHA-256: 7A90AB7EDA232C54320998C01297159FC13AAE4C1441F02586DE2DA1F9555224

3. Folder Executable
Berisi dua berkas berikut:
- the-lost-island.exe: Build Windows x86_64 mandiri (PCK tertanam di dalam executable, dapat langsung dijalankan tanpa instalasi Godot Engine, Python, ataupun koneksi internet). Ukuran 161.970.536 byte (sekitar 154,47 MB), SHA-256: 6BD63B0AA3FFB0FA91660D136F6971F018BD3192B7F641C3339F5E3D46F5FD02.
- THIRD_PARTY_NOTICES.txt: Daftar lengkap atribusi dan lisensi aset pihak ketiga yang digunakan dalam aplikasi.


3. RINGKASAN APLIKASI DAN ALUR KAMPANYE

The Lost Island mengisahkan seorang awak kapal yang terdampar setelah badai di kepulauan kuno yang tidak tercantum di peta. Pemain harus menyelesaikan tantangan pada setiap pulau untuk membuka jalan pulang.

Alur Kampanye (Tutorial dan 3 Pulau):
- Pantai Latihan (Tutorial): Pengenalan bertahap kontrol gerak, kamera, lompat, interaksi, serta latihan dasar serangan pedang, bertahan (block), menghindar (dodge), dan penggunaan ramuan.
- Peta Pelayaran (Voyage Map): Peta laut interaktif untuk memilih dan membuka pulau secara berurutan, melanjutkan checkpoint tersimpan (Lanjutkan), atau memutar ulang pulau yang sudah ditamatkan (Main Ulang) tanpa menimpa progres kampanye utama.
- Pulau 1 (Hutan Puncak): Pulau prosedural berbenih seluas 250 x 250 meter dengan tiga bioma (Grassland, Forest, Rocky Highlands), teka-teki Pilar Simbol (6 pilar), Jalur Energi (4 hingga 5 panel), jalur pendakian dengan shortcut tengah, tiga artefak, serta pertarungan boss Penjaga Gerbang.
- Pulau 2 (Reruntuhan Pasang): Pulau kanal terendam dengan teka-teki Rumah Pompa, Katup Pasang, lintasan Akuaduk beserta shortcut, suplai opsional Gudang Pasang, dan boss Penjaga Pasang.
- Pulau 3 (Tanjung Mercusuar): Tanjung basalt berkabut dengan teka-teki Kebun Cermin (pantulan cahaya), Ruang Pemberat (keseimbangan torsi), Punggung Tebing, boss Penjaga Mercusuar (serangan 3 lajur cahaya dan 2 fase), aktivasi suar mercusuar dengan tombol E, hingga mencapai dermaga terakhir (TAMAT).
- Layar Kredit (Nama dan NIM Pembuat): Dapat diakses langsung oleh pengguna melalui tombol Kredit pada Menu Utama maupun layar Pulau Selesai, menampilkan nama tim, daftar nama lengkap beserta NIM keempat pembuat aplikasi, informasi mata kuliah dan dosen pengampu, serta ringkasan atribusi aset pihak ketiga.

Sistem Progres, Save, dan Retry:
- Progres disimpan otomatis ke berkas JSON lokal versi 4 setiap 5 detik dan pada setiap pencapaian milestone (serta dapat disimpan manual lewat menu jeda Esc). Format v4 mendukung migrasi otomatis dari save versi v1 sampai v3.
- Perpindahan antarpulau melalui Peta Pelayaran membawa HP, stamina, dan sisa ramuan pemain sambil mengarsipkan progres pulau yang telah diselesaikan.
- Kematian saat eksplorasi mengembalikan pemain ke checkpoint aktif (sisa ramuan tetap dan tidak dipulihkan gratis). Kematian saat melawan boss mengembalikan HP, stamina, dan jumlah ramuan persis ke kondisi snapshot sebelum boss dibangunkan.


4. TEKNIK KOMPUTER GRAFIS YANG DIIMPLEMENTASIKAN

- Procedural Seeded Terrain dan Validasi Layout: Pembentukan mesh heightfield 201 x 201 beserta collision triangle identik berdasarkan seed, lengkap dengan validasi flood-fill, batasan kemiringan rute, area datar objektif (keepout), serta fallback otomatis ke layout baseline yang valid.
- Enam Belas Custom Shader (.gdshader pada OpenGL Compatibility):
  1. shaders/island/island_water.gdshader (riak air analitik per fragmen, tint perairan dangkal, dan garis busa pantai)
  2. shaders/island/island_terrain.gdshader (detail noise triplanar dunia-ruang dan pewarnaan bioma)
  3. shaders/island/island_sky.gdshader (gradien langit prosedural dari zenit ke horizon)
  4. shaders/island/foliage_sway.gdshader (animasi tiupan angin pada pohon dan semak MultiMesh)
  5. shaders/island/canopy_blob.gdshader (shading kanopi bergaya low-poly)
  6. shaders/island/landmark_beam.gdshader (tiang cahaya aditif penanda tujuan dari jarak jauh)
  7. shaders/island/energy_gate.gdshader (efek visual segel dan gerbang energi)
  8. shaders/island/island_stone.gdshader (material batu reruntuhan kuno)
  9. shaders/island/rail_cutaway.gdshader (efek transparansi cutaway pagar saat menghalangi pandangan kamera)
  10. shaders/characters/toon_character.gdshader (shading karakter bergaya low-poly/toon)
  11. shaders/characters/character_outline.gdshader (garis tepi siluet karakter)
  12. shaders/characters/rune_glow.gdshader (efek emisi rune pada penjaga kuno)
  13. shaders/characters/rune_halo.gdshader (efek halo energi pada penjaga kuno)
  14. shaders/boss/telegraph_zone.gdshader (visualisasi area bahaya serangan boss di lantai arena)
  15. shaders/ui_backdrop_blur.gdshader (efek blur latar belakang pada menu dan jeda)
  16. shaders/ui_island_map.gdshader (rendering peta navigasi pulau interaktif)
- Pencahayaan dan Atmosfer: DirectionalLight3D dengan 2-split shadow sejauh 80 meter, ambient cahaya sejuk-hangat, tonemap Filmic, kabut eksponensial warna horizon, awan low-poly berputar, serta partikel debu atmosfer.
- Animasi dan Umpan Balik Visual: AnimationTree berlapis yang memadukan animasi locomotion kaki dengan serangan upper-body (OneShot), animasi skeletal authored untuk aksi minum ramuan dan boss Golem 28 tulang, guncangan kamera berbasis frustum offset, hit-stop, flash putih saat kena hit, dan efek partikel CPUParticles3D.


5. CARA MENJALANKAN EXECUTABLE (WINDOWS 64-BIT)

1. Buka folder Executable lalu jalankan file the-lost-island.exe.
2. Aplikasi berjalan 100 persen offline dan tidak membutuhkan instalasi Godot Engine, Python, ataupun server eksternal.
3. Catatan Windows SmartScreen: Karena executable belum ditandatangani sertifikat komersial (unsigned), Windows Defender SmartScreen dapat menampilkan peringatan "Windows protected your PC". Klik "More info", lalu pilih "Run anyway".
4. Lokasi penyimpanan lokal (save dan preferensi pemain di Windows):
   - Save permainan: %APPDATA%\Godot\app_userdata\The Lost Island\island_save.json
   - Preferensi kontrol: %APPDATA%\Godot\app_userdata\The Lost Island\control_preferences.cfg
   - Preferensi audio: %APPDATA%\Godot\app_userdata\The Lost Island\audio_preferences.cfg
5. Opsi baris perintah (opsional):
   - Menjalankan pada profil playtest terpisah agar tidak mengubah save utama: the-lost-island.exe -- --playtest
   - Menjalankan tanpa menulis save ke disk: the-lost-island.exe -- --qa-no-save


6. CARA MEMBUKA SOURCE CODE DAN ASSETS DI GODOT ENGINE

Kebutuhan: Godot Engine 4.7.2 Standard (bukan versi .NET/Mono).
Unduhan resmi: https://godotengine.org/download/archive/4.7.2-stable/

Langkah membuka di Godot Editor:
1. Ekstrak file The-Lost-Island-Source-Code-and-Assets.zip ke folder lokal (misalnya D:\Projects\The-Lost-Island-Project\).
2. Buka Godot Engine 4.7.2 Standard, lalu klik tombol Import.
3. Pilih file project.godot di dalam folder hasil ekstrak, kemudian klik Import & Edit.
4. Tunggu hingga proses import awal aset selesai. Catatan: pada Godot 4.7.2 di Windows, import pertama dari salinan baru terkadang dapat mengalami crash intermiten saat reimport font; bila hal tersebut terjadi, cukup buka dan jalankan import ulang satu kali lagi dan proyek akan terbuka normal.
5. Tekan tombol F5 (atau klik tombol Play) untuk menjalankan main scene (res://scenes/world/island_game.tscn).

Alternatif melalui terminal/PowerShell dari dalam folder project:
- Membuka editor: godot --editor --path .
- Langsung memainkan game: godot --path .


7. DAFTAR KONTROL PERMAINAN

- W, A, S, D: Bergerak relatif terhadap arah kamera.
- Mouse: Memutar sudut pandang kamera (yaw 360 derajat, pitch 20 hingga 65 derajat).
- Scroll Wheel: Mengatur jarak zoom kamera (4 meter hingga 14 meter).
- Shift (tahan): Berlari cepat (sprint).
- Space: Melompat.
- Klik Kiri (LMB): Menyerang dengan pedang (combo 3-hit sesuai timing window).
- Klik Kanan (RMB, tahan): Bertahan atau block (sisa damage 25 persen dari segala arah, memakai stamina).
- Alt: Mengelak atau dodge (memakai stamina, memberikan i-frames singkat).
- Q: Meminum ramuan penyembuh (durasi 1,5 detik; batal jika terkena serangan).
- E: Berinteraksi dengan objek (pilar, panel, socket, altar, ramuan, tuas, suar mercusuar).
- M: Membuka atau menutup Peta Pulau aktif (permainan dijeda saat peta terbuka).
- Esc: Membuka menu Jeda dan Pengaturan (volume audio, sensitivitas kamera, guncangan kamera, dan preferensi gerak).


8. KREDIT DAN LISENSI ASET PIHAK KETIGA

Seluruh kode permainan, 16 custom shader, desain pulau/puzzle/boss, serta animasi boss dan minum ramuan dibuat oleh tim Aku Suka Embegeh. Aset pihak ketiga dalam paket ini menggunakan lisensi terbuka (rincian lengkap tersedia pada Executable/THIRD_PARTY_NOTICES.txt):

- Godot Engine 4.7.2 (MIT License)
- Godot Editor MCP 2026.10.20.1 oleh hybridindie (MIT License; dikecualikan dari export game)
- KayKit Adventurers 2.0, Character Animations 1.1, Forest Nature 1.0, Dungeon 1.1, dan Medieval Hexagon 1.0 oleh Kay Lousberg (CC0 1.0)
- Kenney UI Pack, UI Pack - Adventure 1.0, Fantasy UI Borders, Input Prompts, Kenney Fonts, Interface Sounds, RPG Audio, Particle Pack, Rune Pack, dan model track Starter Kit Racing oleh Kenney (CC0 1.0)
- Stan - The Golem oleh Shyr di itch.io (CC0 1.0) — diadaptasi ke rig boss
- Rock Golem oleh Joseph George di BlendSwap (CC0 1.0)
- Crystal oleh iPoly3D dan Flower A oleh Isa Lousberg di Poly Pizza (CC0 1.0)
- Font Cinzel dan Nunito via Google Fonts (SIL Open Font License 1.1)
- Ikon UI game-icons.net oleh Lorc, Delapouite, Skoll, Sbed (CC BY 3.0) serta Zeromancer (CC0 1.0)
- Audio OpenGameArt: Tinysized SFX oleh Vehicle, 80 CC0 RPG SFX oleh rubberduck, Forest Ambience oleh TinyWorlds, Sea and River Wave Sounds oleh RandomMind, Children's Game Music 2 oleh heartade, dan Boss Battle Theme oleh CleytonKauffman (seluruhnya CC0 1.0)

Tim Aku Suka Embegeh — Komputer Grafis — Fakultas Ilmu Komputer, Universitas Brawijaya
