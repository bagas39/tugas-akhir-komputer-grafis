================================================================================
THE LOST ISLAND — PROYEK FINAL KOMPUTER GRAFIS
================================================================================

1. IDENTITAS PROYEK & TIM
--------------------------------------------------------------------------------
Judul Gim         : The Lost Island
Genre / Platform  : 3D Exploration Action-Adventure (PC Windows, Single-Player, Offline)
Mata Kuliah       : Komputer Grafis
Dosen Pengampu    : Agi Putra Kharisma, S.T., M.T.
Tahun Ajaran      : Semester Ganjil 2026/2027
Institusi         : Fakultas Ilmu Komputer, Universitas Brawijaya
Nama Tim          : Aku Suka Embegeh

Anggota Tim:
- MUHAMMAD GHAZY HUMAIDI       (NIM: 245150200111071)
- ALIF KUSUMA FAUZAN           (NIM: 245150201111051)
- AULIYA RAHMAN ARIANTO        (NIM: 245150207111093)
- ALKHWARIZMI WIDYA BAGASKARA  (NIM: 245150200111068)

Engine            : Godot Engine 4.7.2 Standard (GDScript, gl_compatibility)
Commit Sumber     : f19a7b9 (branch: main)
Tanggal Build     : 2 Desember 2026


2. STRUKTUR ISI PAKET PROYEK FINAL
--------------------------------------------------------------------------------
Folder ini memuat tiga artefak utama sesuai ketentuan Proyek Final:

1) README.txt
   Dokumen panduan lengkap untuk menjalankan aplikasi, membuka source code,
   kontrol permainan, ringkasan fitur grafika, dan kredit aset.

2) The-Lost-Island-Source-Code-and-Assets.zip
   Arsip lengkap project Godot (source code GDScript, scene .tscn, 16 custom
   shader .gdshader, aset 3D/audio/font/UI/ikon, konfigurasi import & preset,
   dan dokumentasi desain/implementasi). Tidak menyertakan folder cache .godot/,
   cache .git/, maupun file mentah Mixamo.
   - Ukuran : 112.159.023 byte (~106,96 MB)
   - SHA-256: 0B3C55836C7724949BCD2194A08EFC72BAEA4BB6895FBD52A1C9B0509E3ACCDF

3) Executable\
   - the-lost-island.exe
     Build Windows x86_64 mandiri (embed_pck=true, tidak memerlukan instalasi
     Godot Engine, Python, ataupun koneksi internet).
     Ukuran : 161.968.456 byte (~154,47 MB)
     SHA-256: 3E1897B4813D5DC941793F4AD79563CEA2CF7116D39EC6899BBD3375621457AF
   - THIRD_PARTY_NOTICES.txt
     Daftar lengkap atribusi & lisensi pihak ketiga (MIT, CC0, CC BY 3.0, OFL).


3. RINGKASAN APLIKASI & ALUR KAMPANYE
--------------------------------------------------------------------------------
The Lost Island menceritakan seorang awak kapal yang terdampar setelah badai
dan harus melewati rangkaian tiga pulau kuno untuk dapat pulang.

Alur Kampanye (Tutorial + 3 Pulau):
- Pantai Latihan (Tutorial)
  Pengenalan bertahap kontrol gerak, pandang kamera, lompat, interaksi, serta
  latihan dasar serangan, blok, dodge, dan ramuan.
- Peta Pelayaran (Voyage Map)
  Peta laut interaktif untuk memilih dan membuka pulau secara berurutan,
  melanjutkan checkpoint (Lanjutkan), atau memutar ulang pulau yang sudah
  tamat (Main Ulang) tanpa menimpa simpanan utama.
- Pulau 1: Hutan Puncak
  Pulau prosedural berbenih (250 x 250 m, bioma Grassland, Forest, Rocky
  Highlands). Memuat puzzle Pilar Simbol (6 pilar), Jalur Energi (4-5 panel),
  jalur pendakian & shortcut tengah, tiga artefak, serta boss Penjaga Gerbang.
- Pulau 2: Reruntuhan Pasang
  Pulau kanal terendam dengan teka-teki Rumah Pompa, Katup Pasang, lintasan
  Akuaduk + shortcut, Gudang Pasang opsional, dan boss Penjaga Pasang.
- Pulau 3: Tanjung Mercusuar
  Tanjung basalt berkabut dengan teka-teki Kebun Cermin (pantulan cahaya),
  Ruang Pemberat (keseimbangan torsi), Punggung Tebing, boss Penjaga Mercusuar
  (3 lajur cahaya, 2 fase), aktivasi suar dengan [E], hingga dermaga akhir
  (TAMAT).

Sistem Progres, Save & Retry:
- Simpanan lokal JSON v4 (autosave setiap 5 detik dan pada milestone, serta
  simpan manual di menu jeda Esc) mendukung migrasi dari save v1-v3.
- Perpindahan antarpulau melalui Peta Pelayaran membawa HP, stamina, dan
  ramuan tersisa sambil mengarsipkan progres pulau yang telah diselesaikan.
- Kematian saat eksplorasi mengembalikan pemain ke checkpoint aktif (tanpa
  memulihkan ramuan terpakai); kematian saat melawan boss mengembalikan HP,
  stamina, dan ramuan persis ke snapshot sebelum boss dibangunkan.


4. TEKNIK KOMPUTER GRAFIS YANG DIIMPLEMENTASIKAN
--------------------------------------------------------------------------------
- Procedural Seeded Terrain & Layout Generation
  Mesh heightfield 201 x 201 + collision triangle yang identik berdasarkan seed,
  validasi flood-fill, batasan kemiringan jalur, keepout arena, serta fallback
  otomatis ke layout baseline yang valid.
- 16 Custom Shader (.gdshader, OpenGL Compatibility):
  * shaders/island/island_water.gdshader       (riak air analitik, tint dangkal, busa pantai)
  * shaders/island/island_terrain.gdshader     (detail triplanar noise & warna bioma)
  * shaders/island/island_sky.gdshader         (gradien langit prosedural)
  * shaders/island/foliage_sway.gdshader       (animasi tiupan angin pada MultiMesh)
  * shaders/island/canopy_blob.gdshader        (shading kanopi rendah-poli)
  * shaders/island/landmark_beam.gdshader      (tiang cahaya aditif penanda tujuan)
  * shaders/island/energy_gate.gdshader        (efek segel & gerbang energi)
  * shaders/island/island_stone.gdshader       (tekstur batu kuno)
  * shaders/island/rail_cutaway.gdshader       (cutaway pagar saat terhalang kamera)
  * shaders/characters/toon_character.gdshader (shading karakter bergaya low-poly/toon)
  * shaders/characters/character_outline.gdshader (garis tepi siluet karakter)
  * shaders/characters/rune_glow.gdshader      (emisi rune penjaga)
  * shaders/characters/rune_halo.gdshader      (halo energi penjaga)
  * shaders/boss/telegraph_zone.gdshader       (penanda area bahaya serangan boss)
  * shaders/ui_backdrop_blur.gdshader          (blur latar belakang menu/jeda)
  * shaders/ui_island_map.gdshader             (rendering peta pulau interaktif)
- Pencahayaan & Atmosfer
  DirectionalLight3D dengan 2-split shadow (80 m), ambient cahaya dingin-hangat,
  tonemap Filmic, kabut eksponensial horizon, awan low-poly, dan partikel debu.
- Animasi & Umpan Balik Visual
  AnimationTree layered (locomotion kaki + OneShot serang badan atas), animasi
  skeletal authored untuk minum ramuan dan boss Golem 28-bone, camera shake
  (frustum offset), hit-stop, flash hit, serta particle burst (CPUParticles3D).


5. CARA MENJALANKAN EXECUTABLE (WINDOWS 64-BIT)
--------------------------------------------------------------------------------
1. Buka folder Executable\ dan jalankan file:
   the-lost-island.exe
2. Aplikasi berjalan 100% offline dan tidak membutuhkan Godot Editor atau
   dependensi eksternal tambahan.
3. Catatan Windows SmartScreen:
   Karena executable belum ditandatangani sertifikat komersial (unsigned),
   Windows Defender SmartScreen mungkin menampilkan peringatan "Windows
   protected your PC". Klik "More info" lalu "Run anyway".
4. Lokasi file simpanan lokal (save & preferensi):
   %APPDATA%\Godot\app_userdata\The Lost Island\island_save.json
   %APPDATA%\Godot\app_userdata\The Lost Island\control_preferences.cfg
   %APPDATA%\Godot\app_userdata\The Lost Island\audio_preferences.cfg
5. Opsi baris perintah (opsional):
   - Profil playtest terpisah (tidak menimpa simpanan utama):
     the-lost-island.exe -- --playtest
   - Menjalankan tanpa menyimpan ke disk:
     the-lost-island.exe -- --qa-no-save


6. CARA MEMBUKA SOURCE CODE + ASSETS DI GODOT ENGINE
--------------------------------------------------------------------------------
Kebutuhan: Godot Engine 4.7.2 Standard (bukan versi .NET).
Unduhan resmi: https://godotengine.org/download/archive/4.7.2-stable/

Langkah-langkah:
1. Ekstrak file The-Lost-Island-Source-Code-and-Assets.zip ke folder kerja
   lokal (misalnya D:\Projects\The-Lost-Island-Project\).
2. Buka Godot Engine 4.7.2 Standard -> klik "Import".
3. Arahkan ke file project.godot di dalam folder hasil ekstrak, lalu klik
   "Import & Edit".
4. Tunggu proses import awal aset selesai.
   Catatan: Pada Godot 4.7.2 di Windows, import pertama kali dari salinan baru
   kadang dapat mengalami crash intermiten saat reimport font. Jika terjadi,
   cukup buka dan import kembali satu kali — aset selanjutnya akan terbaca
   normal.
5. Tekan F5 (atau klik tombol Play) untuk menjalankan main scene
   (res://scenes/world/island_game.tscn).

Alternatif lewat terminal / PowerShell di folder project:
- Buka editor : godot --editor --path .
- Jalankan gim: godot --path .


7. DAFTAR KONTROL PERMAINAN
--------------------------------------------------------------------------------
W / A / S / D          : Bergerak relatif terhadap arah kamera
Mouse                  : Memutar sudut pandang kamera (360° yaw, 20°-65° pitch)
Scroll Wheel           : Zoom kamera masuk / keluar (4 m - 14 m)
Shift (tahan)          : Berlari cepat (sprint)
Space                  : Melompat
Klik Kiri (LMB)        : Serangan pedang (combo 3-hit mengikuti timing window)
Klik Kanan (RMB, tahan): Bertahan / Block (sisa damage 25%, memakai stamina)
Alt                    : Mengelak / Dodge (memakai stamina, memiliki i-frames)
Q                      : Minum ramuan penyembuh (1,5 dtk; batal jika terkena hit)
E                      : Interaksi (pilar, panel, socket, altar, ramuan, tuas, suar)
M                      : Membuka / menutup Peta Pulau aktif (permainan dijeda)
Esc                    : Membuka menu Jeda & Pengaturan (volume, sensitivitas, dll.)


8. KREDIT & LISENSI ASET PIHAK KETIGA
--------------------------------------------------------------------------------
Seluruh kode, shader utama, desain pulau/puzzle/boss, dan animasi boss/minum
dikembangkan oleh tim Aku Suka Embegeh. Aset pihak ketiga dalam repository
dan executable menggunakan lisensi terbuka sebagai berikut (rincian lengkap
tersedia di Executable\THIRD_PARTY_NOTICES.txt dan THIRD_PARTY_NOTICES.md):

- Godot Engine 4.7.2 (MIT License)
- Godot Editor MCP 2026.10.20.1 oleh hybridindie (MIT License; dikecualikan dari export)
- KayKit Adventurers 2.0, Character Animations 1.1, Forest Nature 1.0,
  Dungeon 1.1, Medieval Hexagon 1.0 oleh Kay Lousberg (CC0 1.0)
- Kenney UI Pack, UI Pack - Adventure 1.0, Fantasy UI Borders, Input Prompts,
  Kenney Fonts, Interface Sounds, RPG Audio, Particle Pack, Rune Pack, dan
  model track Starter Kit Racing oleh Kenney (CC0 1.0)
- Stan - The Golem oleh Shyr, itch.io (CC0 1.0) — diadaptasi ke rig boss
- Rock Golem oleh Joseph George, BlendSwap (CC0 1.0)
- Crystal oleh iPoly3D & Flower A oleh Isa Lousberg, Poly Pizza (CC0 1.0)
- Font Cinzel & Nunito via Google Fonts (SIL Open Font License 1.1)
- Ikon UI game-icons.net oleh Lorc, Delapouite, Skoll, Sbed (CC BY 3.0) & Zeromancer (CC0)
- Audio OpenGameArt: Tinysized SFX (Vehicle), 80 CC0 RPG SFX (rubberduck),
  Forest Ambience (TinyWorlds), Sea & River Wave Sounds (RandomMind),
  Children's Game Music 2 (heartade), Boss Battle Theme (CleytonKauffman) (CC0 1.0)

================================================================================
Tim Aku Suka Embegeh — Komputer Grafis — FILKOM Universitas Brawijaya
================================================================================
