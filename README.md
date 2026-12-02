# The Lost Island

Gim **3D exploration action-adventure** untuk tugas akhir mata kuliah **Komputer Grafis**, dikembangkan oleh tim **Aku Suka Embegeh**. Pemain menjelajahi tiga pulau, memecahkan teka-teki, mengumpulkan artefak, dan menghadapi penjaga untuk membuka jalan pulang.

| Teknologi | Konfigurasi |
|---|---|
| Engine | **Godot Engine 4.7.2 Standard** |
| Bahasa | **GDScript** |
| Renderer | **Compatibility / OpenGL** |
| Platform rilis | Windows x86_64 |
| Mode permainan | Single-player, offline |
| Scene utama | `scenes/world/island_game.tscn` |

## Unduh dan mainkan

Unduhan publik tersedia di **[GitHub Releases — v1.0.0](https://github.com/ghazthiskc19/tugas-akhir-komputer-grafis/releases/tag/v1.0.0)**:

- [Executable Windows](https://github.com/ghazthiskc19/tugas-akhir-komputer-grafis/releases/download/v1.0.0/the-lost-island.exe).
- [Source code dan aset](https://github.com/ghazthiskc19/tugas-akhir-komputer-grafis/releases/download/v1.0.0/The-Lost-Island-Source-Code-and-Assets.zip).
- [Panduan paket final](https://github.com/ghazthiskc19/tugas-akhir-komputer-grafis/releases/download/v1.0.0/README.txt).
- [Atribusi dan lisensi aset](https://github.com/ghazthiskc19/tugas-akhir-komputer-grafis/releases/download/v1.0.0/THIRD_PARTY_NOTICES.txt).

Unduh executable beserta berkas atribusinya, simpan dalam folder yang sama, lalu buka `the-lost-island.exe`. Pemain **tidak perlu memasang Godot, Python, atau server MCP**. Game tidak memerlukan koneksi internet saat dimainkan.

Folder `exports/` hanya untuk hasil build lokal dan tidak disimpan di Git. Gunakan tautan Releases di atas, bukan tautan ke folder export dalam repository.

## Memainkan The Lost Island (kampanye Pulau 1–3)

**Mulai Petualangan** membuka **Pantai Latihan** untuk mempelajari kontrol. Setelah latihan, berangkat melalui **Peta Pelayaran**.

| Pulau | Tantangan utama | Penjaga |
|---|---|---|
| **1 — Hutan Puncak** | Pilar Simbol, Jalur Energi, pendakian dan shortcut | Penjaga Gerbang |
| **2 — Reruntuhan Pasang** | Rumah Pompa, Katup Pasang, lintasan Akuaduk | Penjaga Pasang |
| **3 — Tanjung Mercusuar** | Kebun Cermin, Ruang Pemberat, Punggung Tebing | Penjaga Mercusuar |

Di setiap pulau, kumpulkan tiga artefak, pasang pada socket arena, dan kalahkan penjaganya. **Pulau berikutnya terbuka setelah mencapai dermaga**, bukan hanya setelah boss kalah. Di Pulau 3, nyalakan suar setelah mengalahkan penjaga, lalu capai dermaga terakhir untuk menyelesaikan kampanye.

Peta Pelayaran menyediakan **Lanjutkan** untuk pulau aktif dan **Main Ulang** untuk pulau yang sudah selesai. Replay memakai sesi terpisah tanpa menimpa save kampanye. Peta navigasi pulau aktif dibuka dengan **M**.

Mode prosedural memakai seed: Pulau 1 memvariasikan layout dan posisi modul; Pulau 2 mempertahankan rute puzzle dengan variasi penempatan; Pulau 3 mempertahankan rute dan solusi, dengan variasi dekorasi serta suplai opsional.

### Kontrol

| Tombol | Aksi |
|---|---|
| W A S D | Bergerak relatif terhadap kamera |
| Mouse / scroll | Memutar kamera / mengatur zoom |
| Shift (tahan) | Sprint |
| Space | Lompat |
| Klik kiri | Serangan pedang, combo tiga hit |
| Klik kanan (tahan) | Block dengan stamina |
| Alt | Dodge dengan stamina |
| Q | Minum ramuan |
| E | Interaksi, mengambil artefak, memasang socket, mengaktifkan tuas atau suar |
| M | Membuka/menutup peta pulau |
| Esc | Jeda, pengaturan, dan akses ke Peta Pelayaran |

Keyboard dan mouse menjadi kontrol utama. Right-stick dapat memutar kamera, tetapi mapping gamepad penuh belum tersedia dan perangkat fisik belum diuji.

### Save, Continue, dan retry

- Progres disimpan otomatis dan dapat disimpan manual melalui menu jeda. **Lanjutkan dari Simpanan** memulihkan latihan, peta, atau checkpoint pulau terakhir.
- Perpindahan pulau membawa HP, stamina, dan sisa ramuan, sambil menyimpan progres pulau sebelumnya.
- Kematian saat eksplorasi mengembalikan pemain ke checkpoint. Artefak dan puzzle yang sudah selesai tetap tersimpan; ramuan yang terpakai tidak dikembalikan.
- Retry boss memakai snapshot HP, stamina, dan ramuan saat altar pertama diaktifkan; boss kembali ke fase pertama dengan HP penuh.
- Format save aktif **v4** dapat membaca v1–v3. Membuka save lama tidak langsung menulis ulang file; penyimpanan berikutnya memakai v4, yang tidak dapat dibuka oleh build lama.

Lokasi save di Windows: `%APPDATA%\Godot\app_userdata\The Lost Island\island_save.json`.

Untuk playtest dengan save terpisah:

```powershell
.\the-lost-island.exe -- --playtest
```

Preferensi kontrol dan volume tetap memakai pengaturan lokal. Lihat [panduan playtest buta](docs/implementation/ACCEPTANCE_CHECKLIST.md#playtest-buta-tiga-pulau).

## Membuka project

1. Pasang atau ekstrak [Godot 4.7.2 Standard](https://godotengine.org/download/archive/4.7.2-stable/), sesuai `godot-version.txt`. Versi .NET tidak diperlukan.
2. Clone repository ini atau ekstrak arsip source dari Releases.
3. Di Godot Project Manager, pilih **Import**, lalu pilih **`project.godot`** di root project.
4. Tunggu import aset selesai, kemudian tekan **F5** untuk menjalankan game. **F6** hanya menjalankan scene yang sedang terbuka.

Jika executable Godot sudah tersedia sebagai perintah `godot`, jalankan dari root project:

```powershell
godot --editor --path .
godot --path .
```

Godot Standard cukup untuk membuka dan memainkan project. Plugin pada `addons/godot_mcp/` merupakan tooling editor opsional, bukan kebutuhan pemain; petunjuknya ada di [setup development](docs/kebutuhan-development.md).

## Teknik komputer grafis

- **Terrain prosedural:** heightfield berbenih, mesh dan collision, validasi jalur, serta fallback layout.
- **Karakter dan kamera 3D:** kamera third-person, animasi skeletal, dan blending gerak dengan serangan melalui `AnimationTree`.
- **Custom shader:** air dan busa pantai, terrain, langit, foliage sway, toon/outline karakter, rune glow, telegraph boss, serta cutaway pagar yang menghalangi pandangan.
- **Pencahayaan dan atmosfer:** cahaya terarah, bayangan, fog, dan partikel lingkungan.
- **Presentasi:** efek serangan, hit-stop, guncangan kamera, peta navigasi, dan blur/transisi UI.
- **Instancing:** `MultiMesh` untuk penggambaran elemen lingkungan berulang.

## Export Windows

Pasang **Export Templates 4.7.2** melalui **Editor → Manage Export Templates**. Pilih preset **Windows Desktop** di **Project → Export**.

Contoh dari PowerShell di root project:

```powershell
New-Item -ItemType Directory -Force exports/windows | Out-Null
godot --headless --path . --export-release "Windows Desktop" exports/windows/the-lost-island.exe
```

Preset menghasilkan executable Windows x86_64 dengan PCK tertanam. Tooling editor, dokumentasi, file kerja sementara, dan FBX Mixamo mentah dikecualikan dari export. Sertakan atribusi serta lisensi yang relevan ketika mendistribusikan build; lihat [panduan paket final](README.txt) dan [manifest rilis](docs/proyek-final/RELEASE_MANIFEST.txt).

## Struktur

```text
project.godot                  Konfigurasi dan main scene
godot-version.txt              Versi engine yang digunakan tim
scenes/                        Scene dunia, karakter, objektif, UI, dan lab
scripts/                       Gameplay, terrain, save, UI, dan pengujian
shaders/                       Shader dunia, karakter, boss, dan UI
assets/third_party/            Aset sumber dan lisensi pihak ketiga
addons/godot_mcp/              Tooling editor opsional
docs/                         Desain, implementasi, laporan, dan panduan
export_presets.cfg             Preset export Windows
```

Cache `.godot/` dan build `exports/` tidak disimpan di Git. File sumber seperti `.gd`, `.tscn`, `.tres`, `.gdshader`, dan `.uid` merupakan bagian project.

## Status dan pengujian

Kampanye tiga pulau sudah diimplementasikan. Uji input otomatis pada build Windows telah mencapai **TAMAT**, termasuk keluar/buka ulang, Continue, dan replay tanpa perubahan byte save kampanye. Regresi terarah mencakup save, puzzle, rute/collision, boss, dan HUD.

**Cakupan & batas verifikasi:** build rilis dan arsip source code telah diuji pada dua komputer Windows anggota tim (ekstrak arsip bersih, import/export Godot 4.7.2, playthrough otomatis seed `42`, serta jalankan `the-lost-island.exe` langsung di desktop). Penilaian rasa kontrol, kesulitan, keterbacaan puzzle Pulau 1–3 secara penuh, mix audio subjektif, gamepad fisik, dan audit visual aset menyeluruh (Gate B/C) tetap memerlukan playtest manusia. Hasil serta cakupan tiap build tercatat di [Acceptance Checklist](docs/implementation/ACCEPTANCE_CHECKLIST.md#kampanye-pulau-13).

## Panduan tim

- [Panduan proyek final dan identitas tim](README.txt).
- [Setup development](docs/kebutuhan-development.md).
- [Implementation Tracker](docs/implementation/IMPLEMENTATION_TRACKER.md).
- [Acceptance Checklist dan playtest](docs/implementation/ACCEPTANCE_CHECKLIST.md).
- [Session Handoff](docs/implementation/SESSION_HANDOFF.md).
- [Inventaris aset](docs/implementation/ASSET_INVENTORY.md).
- [Laporan proyek](docs/laporan/README.md).
- [Catatan migrasi engine](docs/migrasi-godot.md); dokumen historis bukan acuan setup engine aktif.

## Kredit

- **KayKit / Kay Lousberg** dan **Kenney**: karakter, lingkungan, animasi, UI, dan audio berlisensi CC0.
- **Stan — The Golem** oleh Shyr, rig Rock Golem oleh Joseph George, serta aset Poly Pizza oleh iPoly3D dan Isa Lousberg: CC0.
- **Audio OpenGameArt**: Vehicle, rubberduck, TinyWorlds, RandomMind, heartade, dan CleytonKauffman; CC0.
- **Cinzel dan Nunito**: SIL Open Font License 1.1.
- **game-icons.net**: Lorc, Delapouite, Skoll, dan Sbed (CC BY 3.0), serta Zeromancer (CC0).

Sumber, modifikasi, dan teks lisensi tercatat di [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md). FBX Mixamo mentah tidak disertakan dan tidak diperlukan untuk menjalankan game.
