# Acceptance Checklist

Checklist ini dipakai bersama [Implementation Tracker](IMPLEMENTATION_TRACKER.md) dan [Asset Inventory](ASSET_INVENTORY.md). Dokumen dibuat 17 November 2026; bagian Status Kasus, Seed Matrix, dan Test Runs bertanggal 22 November 2026 adalah bukti untuk build/layout **sebelum** pekerjaan penyelesaian Pulau 1 (layout prosedural, save/Continue, landmark, hitmarker) dan harus diuji ulang pada build baru sebelum dianggap berlaku. Kotak yang sudah dicentang di bawah tidak diubah oleh pembaruan 23 November 2026 ini; tidak ada centang baru ditambahkan tanpa bukti.

## Recording Results

Centang skenario hanya setelah semua pemeriksaan di baris tersebut lolos. Catat commit, scene/build, seed, perangkat/input, hasil aktual, dan bukti pada **Test Runs**. Jika sebagian gagal, biarkan `[ ]` dan tulis langkah reproduksi. Setelah perubahan yang memengaruhi skenario, uji ulang sebelum menganggap hasil lama masih berlaku.

Pure logic yang berisiko, seperti konektivitas panel, progress IDs, damage deduplication, dan snapshot restore, layak diberi automated tests saat sistemnya dibuat. Keterbacaan kamera, timing combat, animasi, dan kualitas audio tetap memerlukan pengujian saat dimainkan.

## Kampanye Pulau 1–3

Tanjung Mercusuar menutup kampanye setelah tiga artefak, Penjaga Mercusuar, aktivasi suar, lalu dermaga terakhir. Pulau berikutnya terbuka di dermaga sebelumnya, bukan saat boss kalah. Save v4 mempertahankan progres setiap pulau selesai; v1–v3 dimigrasi di memori tanpa menulis ulang saat dibuka.

Paket Windows lokal: [`exports/pulau-1-3-ready.zip`](../../exports/pulau-1-3-ready.zip). SHA-256 ZIP `762d4dbc5a57d851dad23bc04d36b4a2661e85d55ece8cc6eeac1de8061d4fb8`; SHA-256 EXE `19fb0c9dec1f94fb199707e133552856dfdaf311b92452f2ee38d64fa6e050d6`. ZIP berisi 32 file: EXE, petunjuk, identitas build, atribusi, 23 lisensi, 4 preview dan profil render. CRC ZIP, PNG dan kesamaan byte EXE setelah ekstraksi ke folder berspasi telah diperiksa.

| Area | Hasil verifikasi terarah | Batas |
|---|---|---|
| Save v4 | 261 cek, 0 gagal: migrasi, arsip dua pulau, seed int64, backup dan validasi input puzzle | Build lama tidak membaca save v4 |
| Puzzle Pulau 3 | 135 cek, 0 gagal: pantulan cermin, torsi pemberat, solusi dan pemulihan input parsial | Keterbacaan petunjuk perlu pemain baru |
| Penjaga Mercusuar | 158 cek, 0 gagal: area tiga lajur, lock, block/dodge, dua fase dan snapshot retry | Harness state, bukan penilaian rasa combat |
| Pelayaran dan ending | Pulau 3: 34 cek, 0 gagal; Pulau 1–2: 71 cek, 0 gagal. Save lama, kegagalan tulis, Continue, input parsial, suar dan dermaga diuji melalui modul produksi | Fixture memakai teleport untuk menyiapkan posisi; bukan bukti traversal |
| HUD dan peta | 289 cek, 0 gagal per resolusi 1280×720 dan 900×540; preview render diperiksa. Peta pelayaran tiga pulau lulus regresi | Keyboard/mouse, bukan gamepad fisik |
| Rute Pulau 3 | 402 cek, 0 gagal: fixed, seed `42`/`777`, determinisme, dua jurang, penghalang shortcut, gerbang keluar puncak dan pemulihan save | Walker fisika dan probe; input pemain diuji terpisah |
| Input Pulau 3 | Input otomatis tanpa teleport: dua puzzle, dua lompatan, tiga artefak, shortcut, boss dua fase, suar dan dermaga. PASS 132,8 s simulasi, 0 mati, boss percobaan pertama | Fixture mulai langsung di Pulau 3; bukan alur tiga pulau dari menu |
| Render Pulau 3 | RX 5500M, Compatibility/VSync, 1280×720, 60 frame per area: median 16,58–16,70 ms pada tujuh lokasi, termasuk dua encounter aktif. Waktu pembuatan dunia 2.075,3 ms. Cutaway pagar diperiksa pada screenshot puncak | Wall-clock, bukan GPU time; sampel singkat dan satu mesin |
| Kampanye Windows lengkap | EXE dari ZIP, folder berspasi, seed `42`, jendela 1280×720: tutorial → Pulau 1 → Pulau 2 → keluar dari peta (439,1 s simulasi); proses baru pada slot yang sama → Pulau 3 → **TAMAT** dan replay ketiga pulau (164,8 s). Kedua proses PASS/exit 0; resource dan progres dibawa, save tidak berubah oleh replay | Jendela QA dijaga di foreground; input bot tanpa teleport. Satu PC, bukan sign-off kenyamanan pemain |

Simpanan utama, sidecar dan preferensi kontrol tetap identik byte demi byte setelah seluruh uji paket. Log lokal: `tmp/cape-verification/windows-final-to-map3.log` dan `windows-final-resumed.log`; screenshot tamat dari renderer diperiksa.

### Playtest buta tiga pulau

Jalankan `the-lost-island.exe -- --playtest` untuk slot terpisah dari simpanan utama. Preferensi kontrol dan volume tetap memakai pengaturan lokal.

1. Mulai dari tutorial tanpa memberi urutan solusi. Catat titik pertama pemain kehilangan arah atau tidak memahami interaksi.
2. Periksa bahwa Pulau 2/3 tetap terkunci sebelum dermaga sebelumnya, lalu terbuka sesudahnya. Keluar dari peta dan gunakan **Lanjutkan dari Simpanan** sekali setelah membuka game lagi.
3. Di Tanjung Mercusuar, nilai petunjuk cermin/pemberat, visibilitas bibir lompatan, jalur pulang dan telegraph boss dengan maupun tanpa suara.
4. Setelah boss, pastikan tujuan menyalakan suar terbaca sebelum dermaga terakhir; peta akhir harus menampilkan **TAMAT**. Replay tidak boleh mengubah simpanan kampanye.
5. Catat resolusi, perangkat, area, harapan pemain dan kejadian aktual. Audio/feel, controller fisik, audit aset Gate B/C dan komputer anggota lain tetap gate manual.

## Kampanye Pulau 1–2

Cakupan historis paket dua pulau: tutorial, peta pelayaran, save/Continue dan replay. Pergi ke dermaga, bukan hanya membunuh boss, adalah syarat penyelesaian tiap pulau. Hasil di bagian ini mendahului penambahan Pulau 3; judul akhir Pulau 2 dan batas format save di bawah bukan perilaku build tiga pulau.

Build Windows lokal: [`exports/pulau-1-2-ready.zip`](../../exports/pulau-1-2-ready.zip), SHA-256 `f5bd54de7ede9447c1c5767c333b0e594c410974c286d9025429dc048f6d55e8`. ZIP memuat EXE, petunjuk, atribusi dan 23 file lisensi, 4 preview, serta profil render. Isi ZIP dan SHA-256 EXE setelah ekstraksi diverifikasi.

| Area | Bukti build ini | Batas |
|---|---|---|
| Kampanye Windows — seed `42` | EXE dari ZIP diekstrak ke folder berspasi. Input otomatis di jendela 1280×720, tanpa teleport: tutorial → Pulau 1 → keluar dari peta (238,6 s simulasi); buka EXE lagi di slot yang sama → Pulau 2 → `TAMAT` (162,5 s). Continue memulihkan checkpoint dan artefak; replay kedua pulau tidak mengubah byte save. Kedua proses exit 0, tanpa klik ulang | Simpanan dan pengaturan utama tetap identik. Uji pada satu PC; bot bukan penilaian kenyamanan pemain |
| Pulau 1 — jalur, puzzle, shortcut | Jalur Energi/Pilar Simbol 1.335 cek tanpa gagal pada build ini. Playthrough penuh seed `777` dan mode nonprosedural, Jalan Tengah 22 cek, serta cover 464 cek lulus pada build sebelumnya | Bukan playthrough setiap seed; fairness clue perlu pemain baru |
| Pulau 2 — dunia, cover, progres | Playthrough input seed `777` dan mode nonprosedural lulus pada build sebelumnya. Pada build ini, regresi pelayaran/Continue/replay 66 cek tanpa gagal. Regresi rute/cover/collision sebelumnya: 91 cek (fixed, `42`, `777`) | Rute puzzle tetap authored; render tidak menggantikan uji keterbacaan oleh pemain |
| HUD, klik pertama dan akses keyboard | Compatibility, 1280×720 dan 900×540: 201 cek per resolusi tanpa gagal. Menu, jeda, pengaturan, tutorial dan dua peta diuji. Regresi klik pertama dari judul ke peta: 6 cek tanpa gagal; tes yang sama memunculkan masalah sebelum perbaikan | Keyboard/mouse; belum controller fisik |
| Telegraph dan retry | Render saat ini memperlihatkan telegraph di encounter aktif. Regresi boss sebelumnya: Penjaga Gerbang 122 cek, Penjaga Pasang 383 cek; keduanya lolos cek area damage, lock, block/dodge, dua fase dan retry. Tiga retry tambahan per boss: jumlah node tetap dan 0 orphan | Snapshot terarah, bukan uji beban berjam-jam atau penilaian timing oleh pemain |
| Performa 720p | RX 5500M, Compatibility, VSync, seed `42`, 240 frame per lokasi. Pulau 1 heavy 16,66 ms median (p95 17,37), ranged 16,67 ms (p95 17,14); Pulau 2 lock 16,66 ms (p95 17,17), sluice 16,70 ms (p95 17,33). Menu judul headless 461 ms pada probe dengan beban paralel; membangun pulau pada probe pembanding 4.375 ms. Profil render terpisah mengukur pembuatan Pulau 1 2,82 s / Pulau 2 1,49 s | Wall-clock, bukan GPU time. Satu mesin; pengukuran ulang enam lokasi, bukan semua 26 lokasi historis |
| Format save dan shutdown | v1/v2 tetap bisa dibuka, v3 tetap dipakai. Regresi save 137 cek (migrasi, seed int64 dan backup rusak), tutorial 24, keluar dari judul 28, dari jeda 38 dan dari peta dalam pulau 38; semua tanpa gagal | Pulau 3 masih ditolak sebagai pulau aktif. Format penyimpanan untuk kampanye yang lebih panjang belum dibuat |
| Manual / distribusi | Belum ada penilaian rasa kontrol/kesulitan, mix audio, perangkat gamepad fisik, verifikasi per aset Gate B/C atau PC anggota lain | Jangan menandai gate manual sebagai lulus dari hasil bot |

### Playtest buta sebelum mengerjakan Pulau 3

Berikan ZIP ke pemain yang belum melihat solusi. Dari PowerShell di folder hasil ekstrak, jalankan:

```powershell
.\the-lost-island.exe -- --playtest
```

Ini memakai slot `user://manual_playtest/island_save.json`, terpisah dari save utama. Jangan beri petunjuk selain cara membuka game. Atur ulang volume/kontrol ke nilai pemain setelah pengujian jika nilainya diubah; preferensi tidak diisolasi.

1. **Tutorial → peta.** Mulai petualangan. Catat bila langkah wajib, gerbang berikutnya, atau aksi pada peta tidak terbaca tanpa bantuan.
2. **Kedua pulau.** Catat area dan waktu saat pertama kali buntu: mencari jalur, membaca papan, mengetahui apa yang berubah setelah interaksi, atau menemukan jalan pulang. Jangan berikan urutan solusi.
3. **Kedua boss.** Pada percobaan pertama, catat serangan yang tidak terlihat dari kamera normal dan apakah pemain paham kapan harus menghindar atau memblokir. Ulangi satu percobaan dengan suara game dimatikan lewat mixer Windows, lalu nilai sumber serta arah serangan dari tanda visual.
4. **Pergantian pulau dan save.** Catat apakah peta menjelaskan Pulau 2 masih terkunci sebelum menyelesaikan Pulau 1 di dermaga dan terbuka setelahnya. Tutup game ketika di peta, buka kembali dengan `--playtest`, lalu pilih **Lanjutkan dari Simpanan** sekali. Setelah Pulau 2, pastikan peta menampilkan `TAMAT` dan kedua pulau bisa diulang.
5. **Pendengaran dan perangkat.** Dengan audio aktif, catat efek yang tertutup musik atau bunyi pecah saat pindah konteks. Catat resolusi, perangkat input dan nama area untuk tiap temuan. Uji stik kanan bila kontroler tersedia; aksi lain belum dipetakan ke kontroler.

Simpan catatan `area / apa yang pemain harapkan / apa yang terjadi`, beserta resolusi dan perangkat. Jangan menandai playtest selesai dari regresi otomatis.


## Input, Camera & Combat

- [ ] **A01 — Input modes.** Move, jump, attack, block, dodge, interaction, potion, dan pause tidak saling terpicu. Mouse selalu tertangkap dan memutar kamera tanpa MMB; scroll zoom tetap dalam `4–14 m`. Esc menjeda dan menampilkan cursor + Resume; focus loss menjeda tanpa menangkap ulang otomatis dan tidak meninggalkan tombol/cursor tersangkut. Right-stick diuji; bedakan bukti simulasi input dari perangkat fisik. Belum diuji untuk kontrol baru.
- [ ] **A02 — Camera.** Follow, jump/landing damping, mouse-look yaw 360°, pitch clamp `20°–65°` dan zoom scroll `4–14 m` bekerja. Obstacle tidak otomatis memperpendek jarak; occlusion pemain dan clipping kamera diterima sesuai keputusan pengguna. Kamera tidak otomatis berputar karena arah karakter/attack berubah. Framing terrain, slope, canopy, tebing dan boss tetap perlu review.
- [ ] **A03 — Heading & traversal.** WASD relatif kamera; karakter menghadap arah gerak (S berbalik menghadap kamera) tanpa memutar kamera. Arah melee mendatang mengikuti karakter, tanpa mouse-ground aim dan tanpa lock-on; baru dapat diuji setelah combat diizinkan. Karakter dapat melewati slope/tangga/gap yang diterima desain tanpa menembus collision atau jatuh pada sambungan modul.
- [ ] **A04 — Hit & interaction ownership.** Satu swing memberi damage satu kali per target, bukan setiap frame. Death dan artifact pickup diproses sekali. Prompt hanya menunjuk target yang valid dan input interact tidak mengaktifkan beberapa objek sekaligus.
- [ ] **A05 — Combo.** Input tepat waktu meneruskan tiga hit; early/late input dan hold tidak membuat auto-combo. Karakter tetap bisa berputar selama swing dan hitbox mengikuti arah hadap terkini. Attack tidak memakai stamina atau memperlambat movement; kaki idle/jalan tetap berjalan bersama swing badan atas. Block/dodge tidak memotong animasi attack.
- [x] **A06 — Block & stamina.** Block mengurangi damage dari depan/belakang/samping, melee/projectile/boss, dan menguras stamina saat ditahan meski tidak diserang. Dodge memakai biaya tetap; stamina tidak negatif. Regen delay serta penolakan defense pada resource kurang mengikuti konfigurasi; movement/attack tetap tersedia. *Terbukti oleh regresi tepi tempur 22 Nov 2026 (blok omni-arah by design).*
- [x] **A07 — Dodge.** Damage melee, projectile, dan boss dihindari selama i-frames; damage di luar window tetap berlaku. Collision, jarak, biaya, dan state setelah dodge konsisten. Uji saat stamina cukup, tepat ambang biaya, dan kurang. *Terbukti oleh regresi tepi tempur 22 Nov 2026.*
- [x] **A08 — Potion.** HP dan quantity berubah sekali pada completion. Hit sebelum completion membatalkan tanpa heal/konsumsi. Attack tidak berjalan bersamaan; movement melambat. Uji hit pada batas completion, death, block/dodge, full HP, stok kosong, dan pemakaian berulang sesuai baseline yang dicatat. *Terbukti oleh regresi tepi tempur 22 Nov 2026.*
- [ ] **A09 — Enemy roles.** Standard melee memakai satu swing singkat; heavy memiliki telegraph dan recovery panjang; ranged memakai persiapan dan proyektil lurus. Detection, chase/leash, stagger, serta recovery tidak menyebabkan musuh macet atau menyerang terus tanpa celah.
- [ ] **A10 — Projectile & cover.** Proyektil berhenti pada world/cover sesuai desain, mengenai target yang benar satu kali, tidak homing, dan tidak mengenai pemiliknya secara tidak sengaja. Impact/lifetime membersihkan instance; death/retry tidak menyisakan projectile lama.

## State, Objective & Boss

- [ ] **A11 — Exploration respawn.** HP kembali penuh pada checkpoint aman; healing tersisa tetap dimiliki, healing yang sudah dipakai tidak dipulihkan. Artifact/puzzle/shortcut sesuai progres sesi. Musuh pendakian yang kalah tetap mati. Area lain mengikuti reset rule yang dicatat, tanpa free pickup farming yang tidak disengaja.
- [x] **A12 — Snapshot integrity.** Contoh input uji: HP 70, stamina 45, potion 5 sebelum boss; pakai potion dan mati. Tepat setelah restore, nilainya kembali 70/45/5, bukan HP/stamina maksimum atau penambahan 5 ke sisa stok. Ulangi beberapa kegagalan; snapshot awal tidak berubah dan item tidak berlipat. Angka contoh bukan balancing final. *Terbukti oleh regresi state 22 Nov 2026.*
- [x] **A13 — Transient cleanup.** Mati saat attack, potion, dodge, interaction, atau telegraph tidak membawa timer/hitbox/damage/callback lama ke respawn. Boss kembali penuh/fase pertama; progres pulau bertahan. Aturan keluar sukarela, quit, dan resource di area retry mengikuti baseline D06. *Terbukti oleh regresi tepi tempur dan suite boss 22 Nov 2026.*
- [x] **A14 — Symbol Pillars.** Enam bentuk pilar; lima relasi sebelum/sesudah menentukan satu urutan. Salah reset tanpa damage/potion loss dan mengunci pilar sementara; benar membuka segel. Uji uniqueness atas 720 urutan, interaksi dan persistence; keterbacaan manusia belum dinilai.
- [ ] **A15 — Energy Path.** Empat/lima panel, decoy dan route puzzle; uji trace menyeluruh, minimum press BFS, feedback aliran, interaksi dan persistence.
- [ ] **A16 — Summit Route.** Kaki bukit, satu/dua jump pendek, courtyard melee+ranged, altar, dan shortcut dapat dijangkau. Area combat cukup luas dan cover bekerja. Run bypass musuh tetap dapat mengambil artifact sebelum kedua puzzle; death mempertahankan musuh rute yang telah kalah dan shortcut yang sudah dibuka.
- [x] **A17 — Artifact gate.** Nol/satu/dua artifact tidak dapat mengaktifkan boss. Tiga artifact unik dapat dipasang dan memulai boss melalui interaksi. Uji keenam urutan pengambilan; interaction spam tidak menggandakan item, menghitung artifact dua kali, atau memulai beberapa boss instance. *Terbukti oleh regresi state 22 Nov 2026; lihat Test Runs.*
- [ ] **A18 — Boss patterns.** Arm sweep, slam, dan charge memiliki telegraph yang cocok area damage. Target tidak mengikuti pemain setelah lock. HP tepat 50% masuk fase kedua; dua serangan berurutan mempertahankan tanda dasar. Slam recovery memungkinkan combo tiga hit dengan timing/posisi tepat; block dan i-frames tetap berlaku. Uji kemenangan tanpa potion.
- [ ] **A19 — Ending & restart.** Boss mati membuka gerbang; melewatinya memicu completion sekali. Resource dari attempt menang dipertahankan dan snapshot tidak di-restore lagi. Retry tidak mengulang pemasangan artifact/opening. New Run memulai session baru tanpa membawa progress/seed state yang seharusnya direset.

## World, Presentation & Distribution

- [ ] **A20 — Seed validity.** Setiap seed yang diterima memiliki akses spawn ke semua objective, checkpoint, shortcut, boss, dan completion route. Uji slope, clearance, collision, jump gaps, interaction range, clue visibility, ruang combat, serta navigation; graph connectivity saja belum cukup. Seed sama menghasilkan layout yang dapat direproduksi.
- [ ] **A21 — Generation failure.** Forced invalid placement atau batas regeneration menghasilkan fallback yang sudah valid, bukan loop/loading tanpa akhir atau artifact hilang. Death tidak meregenerasi pulau dengan IDs/seed lain. Uji pembersihan instance jika generation dijalankan ulang untuk New Run.
- [ ] **A22 — UI, narrative & audio.** HUD cocok dengan HP/stamina/potion/artifact aktual; prompt dan control hints sesuai input. Menu/pause/settings/completion bekerja. Opening/outro mengikuti lore. Musik/SFX/ambience tidak hilang, clipping, atau spam; puzzle dan combat tetap dapat dibaca saat mute dan tanpa mengandalkan warna saja.
- [ ] **A23 — Performance & stability.** Hasil dicatat pada mesin, resolusi, seed, serta encounter yang ditentukan. Bandingkan frame time/FPS, loading, dan memory dengan target yang sudah disepakati. Beberapa run/retry/pause tidak menambah instance, audio, atau memory secara terus-menerus. Tidak ada crash, error aktif, atau progres macet yang diketahui.
- [x] **A24 — Standalone offline.** Executable Windows dijalankan di luar Editor tanpa Godot/MCP/Python/server/akun/internet. Resource, font, audio, shader, input, save/session behavior yang dirancang, serta run hingga ending tetap bekerja. Build tidak bergantung pada path absolut mesin pembuat. *Exe final lolos QA sampai ending 22 Nov 2026; jaringan dimatikan tidak diuji terpisah (game tidak memakai jaringan).*
- [ ] **A25 — Fresh clone & release package.** Anggota lain dapat membuka project hasil clone dengan versi yang dipin. Paket ZIP diekstrak ke lokasi baru/path berspasi dan dijalankan beserta file pendampingnya. Versi/commit/hash, kontrol, credits/lisensi, serta known issues tersedia; Gate C inventaris lolos. *Sebagian: fresh clone pada mesin yang sama saja; mesin anggota lain belum.*

## Status historis — 25 November 2026 (Pulau 1)

Tabel Status Kasus, Seed Matrix, dan Test Runs 22–23 November adalah bukti **historis** untuk build `90d2976`/working tree lama. Bukti Pulau 1 pada 25 November tercatat di Test Runs. Bukti lintas pulau ada pada [Kampanye Pulau 1–2](#kampanye-pulau-12); klausul manual tidak dicentang berdasarkan tes otomatis.

Perilaku saat ini: layout prosedural deterministik (akar modul, jalan, 3–5 pack encounter, potion, checkpoint, biome, dermaga; axis-aligned; puzzle internal dan boss authored); save lokal `user://island_save.json` (autosave 5 detik + milestone, simpan manual, Continue dengan resource persis dan snapshot boss asli, New Run meminta konfirmasi); hitmarker/SFX, landmark/sign/hint biome; font Cinzel/Nunito + ikon game-icons dimuat runtime; peta **M** dan blur jeda/transisi. Hanya Pulau 1; Pulau 2/3 belum dibuat. Gameplay terbukti oleh harness, playthrough dirender seed 42 dan EXE `exports/island-one/the-lost-island.exe` (SHA-256 `81ed42e9…4449`, seed 42 PASS) — lihat Test Runs 25 Nov.

### Kontrak untuk A09, A18, A06 (25 Nov 2026; diimplementasikan, harness + playthrough dirender lulus; kotak tetap terbuka karena klausul manual)

- **A09 — Enemy roles (kontrak baru).** **Standard = combo dua pukulan; heavy = pendekatan dipercepat + sapuan lebar tertunda; ranged = semburan tiga tembakan sambil bergerak.** Tiap serangan punya telegraph baru, kunci bidikan/asal terlambat, recovery akhir dibatasi, damage sekali per pukulan lewat `player.receive_damage()` (block/i-frame berlaku). Reset, stagger dan kematian membatalkan rantai/baut tertunda; LOS dan cover memotong tembakan. HP dan damage baseline tidak berubah. Observer QA: `get_attack_windup()`, `get_attack_reach()`, `has_pending_followup`. `enemy_pattern_regression.gd` 72/0 + playthrough dirender seed 42 PASS; **kotak A09 tetap terbuka** karena klausul manual (feel, kesulitan, seed lain).
- **A18 — Boss patterns (kontrak baru).** Boss **fase 1 = dua pukulan beruntun, fase 2 (HP ≤ 50%) = dua atau tiga pukulan (dibatasi, tidak selalu tiga)**; windup cepat/tertunda, telegraph baru per pukulan, recovery penuh di akhir rangkaian, pemilihan serangan sadar-jarak. HP 420, damage 24/38/30 dan ambang 50% tidak berubah. Target terkunci menjelang pelepasan dan tidak mengikuti pemain; combo tiga hit pemain pada recovery akhir tetap dimungkinkan; block dan i-frame berlaku; kemenangan tanpa potion diuji. `get_attack_timing` dipakai sebagai readout QA.
- Teks kasus A09/A18 pada bagian "Input, Camera & Combat" dan "State, Objective & Boss" di atas masih berbunyi kontrak lama (satu swing standard; sapuan/hantaman/terjangan dengan rangkaian dua sesekali). **Baca kontrak di atas sebagai pengganti.** Bukti 22 Nov untuk A09/A18 (bot mengalahkan musuh dan boss; fase 2 tepat 50%) tetap historis dan **tidak** membuktikan kontrak baru.
- **A06 — Block & stamina (kontrak baru, rumus dikonfirmasi):** selain drain 18/s, tiap hit yang diblok memakai stamina `max(8, damage × 0,8)`; kurang → guard break (damage penuh, audio `action_refused`, VFX hurt biasa); terbayar → sisa damage 25% (omni-arah). Centang A06 22 Nov adalah bukti **historis** untuk aturan lama; `combat_edge` 269/0 mencakup aturan baru (harness).
- Kasus tambahan: **S06** cleanup shutdown tanpa leak ObjectDB/resource pada jalur keluar normal dan New Run — klausul agen lulus (shutdown pause 43/0, menu 36/0, window 38/0, source dan EXE tanpa error leak); biome hint terbaca (bagian S05) menunggu penilaian manusia.

## Kasus S01–S05 — didefinisikan 23 November 2026 (tetap berlaku; belum ada centang baru)

Ringkasan perilaku saat itu (diperbarui oleh bagian 25 November di atas): layout prosedural deterministik, save/Continue dan hitmarker/landmark. Hanya Pulau 1. Target build `exports/island-one/the-lost-island.exe` (belum diverifikasi, tanpa hash).

Kasus tambahan yang perlu dibuktikan (semuanya **belum diuji/terbuka** kecuali dicatat di Test Runs):

- [ ] **S01 — Save/Continue.** Save ditulis ke `user://island_save.json`; Continue memulihkan checkpoint, artefak/puzzle/musuh mati/pickup dan HP/stamina/potion persis; autosave 5 detik dan milestone; simpan manual dari jeda.
- [ ] **S02 — Save boss.** Save setelah boss dibangunkan: Continue memulihkan snapshot retry boss yang asli, bukan resource saat save; retry tetap tidak memberi heal gratis.
- [ ] **S03 — Keamanan save.** Membuka menu awal tidak menimpa save; New Run meminta konfirmasi dan batal tidak mengubah save; save rusak/tidak ada ditangani tanpa crash.
- [ ] **S04 — Layout prosedural dinamis.** Seed sama → layout identik; modul, jalan, encounter, potion, checkpoint, biome dan dermaga terjangkau (traversal fisik/playthrough) pada seed yang diuji; puzzle internal dan boss tidak berubah.
- [ ] **S05 — Umpan balik.** Hitmarker dan SFX hit muncul per hit satu kali; landmark dan sign per biome terbaca. Penilaian subjektif manusia terpisah dan belum ada.

Fakta uji yang sudah ada saat ini (bukan kelulusan kasus di atas): layout data 16 seed lolos; terrain seed 42/777/20261117 lolos sebelum resume; regresi save 82 check, 4 suite, 0 gagal. Sisanya pending/berjalan. Tidak ada klaim lintas perangkat, audio subjektif, atau controller fisik.

Pembaruan: layout swap barat–timur (103/97 pada 200 seed, tanpa gagal generate; terukur agen) dan checkpoint authored offset; regresi layout 16 seed dan terrain 42/777/20261117 lolos. Menutup jendela (X/Alt+F4) = simpan-lalu-keluar; pengujian UI masih pending. EXE final belum diklaim; S01–S05 tetap terbuka.

## Status Kasus A01–A25 (22 November 2026)

Kotak **A12, A14, A15 dan A17** dicentang: seluruh klausul kasusnya terbukti, dengan batas pada kolom terakhir. Kasus lain sengaja belum dicentang karena masih ada klausul tanpa bukti penuh (perangkat fisik, mesin lain, build, audio subjektif, kasus tepi). Tabel ini memisahkan bukti bounded dari yang menunggu.

| Kasus | Status | Bukti ada (lihat Test Runs) | Masih menunggu |
|---|---|---|---|
| A01 | PARTIAL | Aksi input memakai physical keycode; playthrough nyata memakai event aksi (gerak, lompat, serang, blok, dodge, interaksi, potion, jeda, gerak mouse). Esc/pause dan Resume diuji sebelumnya pada lab | Right-stick **perangkat fisik**, kehilangan fokus jendela pada island penuh, tombol/cursor tersangkut |
| A02 | PARTIAL | Kamera third-person dipakai penuh oleh playthrough dan traversal | Review framing terrain/slope/canopy/tebing/boss oleh pemain |
| A03 | PARTIAL | Traversal fisik 16/16 rute dengan W relatif kamera; lompat gap puncak pada playthrough | Slope/tangga di seluruh seed; arah hadap diperiksa manual |
| A04–A05 | PARTIAL | Terpakai oleh playthrough nyata (swing, combo, interaksi) dan suite state | Klausul per klausul (combo early/late, hold, dedupe hit per target) pada island penuh |
| A06 | **PASS (dengan batas)** | Regresi tepi tempur: blok mengurangi damage (25%) melee/proyektil/boss, stamina block patah dan resume pada 20, satu penolakan per hold, stamina tidak negatif, biaya dodge/ambang 25 | Batas: blok omni-arah by design (`receive_damage` tidak berarah); angka bukan balancing final |
| A07 | **PASS (dengan batas)** | Batas i-frame 0,18 s diuji untuk melee, proyektil dan boss; dodge pada stamina cukup, tepat ambang, dan kurang | Batas: pemain di-teleport |
| A08 | **PASS (dengan batas)** | Jadwal potion, penyelesaian satu kali, interupsi (hit, dodge, block ditahan, jeda), full HP/stok kosong/berulang, mati saat minum | Batas: pemakaian dalam gerak nyata hanya via playthrough bot |
| A09–A10 | PARTIAL | Tiga musuh dasar dan tiga penjaga puncak dikalahkan oleh bot; proyektil lurus dibersihkan pada retry | Encounter campuran, stagger-edge, proyektil vs cover per kasus |
| A11 | PARTIAL | Musuh mati tetap mati, artefak/puzzle/jembatan bertahan setelah respawn (regresi `--seeds-full` lolos) | Aturan pickup/farming seluruh pulau; klausul area lain |
| A12 | **PASS (dengan batas)** | 70/45/5 dipulihkan persis pada dua retry; snapshot tidak berubah; sisa stok tidak berlipat; setelah kemenangan respawn penuh, bukan snapshot (regresi lolos) | Batas: angka contoh bukan balancing final |
| A13 | **PASS (dengan batas)** | Regresi tepi tempur 248 check, 0 gagal: mati saat attack, potion, dodge, interaksi, telegraph tidak membawa transien ke respawn; boss kembali penuh (suite boss) | Batas: pemain di-teleport; quit/keluar sukarela mengikuti desain (tidak ada abort) |
| A14 | **PARTIAL** | Enam simbol, lima precedence clues dan enumerasi 720 permutasi; wrong press reset + temporary lock | Keterbacaan/fairness belum diuji manusia; automated checks belum dijalankan |
| A16 | PARTIAL | Rute puncak diselesaikan oleh bot (lompat, courtyard, altar, tuas, jembatan); bypass musuh + artefak diuji state | Ruang combat/cover direview pemain |
| A17 | **PASS (dengan batas)** | Enam urutan pengambilan, 0/1/2 artefak tidak mengaktifkan, altar hanya dengan tiga socket, spam tidak menggandakan (regresi `--seeds-full` lolos) | Batas: layout baseline; run bot juga mengaktifkan boss lewat input nyata |
| A18 | PARTIAL | Telegraph terlihat sebelum damage, fase 2 tepat 50%, boss dikalahkan oleh bot dengan retry | Kunci arah tidak mengikuti pemain, chain dua serangan, combo tiga hit pada slam recovery, kemenangan tanpa potion |
| A19 | PARTIAL | Gerbang terbuka setelah kemenangan, completion sekali, resource tidak di-restore; New Run membuat session baru (regresi) + ending bot 3/3 | Klausul retry tidak mengulang opening pada seluruh kasus; ditinjau pasca geometri final |
| A20 | PARTIAL | 20 seed DATA_PASS; traversal baseline 16/16; layout reproduksibel | Run penuh per seed; clearance/jump gap/ruang combat/navigasi per seed |
| A21 | PARTIAL | Layout invalid paksa → fallback valid dengan batas percobaan; New Run membuang root lama | Death tidak meregenerasi pulau diuji eksplisit; fallback pada seed menu |
| A22 | PARTIAL | HUD, kompas, prompt, menu, jeda, intro, outro, mixer audio ada dan di-screenshot | **Audio subjektif** (mix, clipping, spam, loop), mute readability, review pengguna |
| A23 | PARTIAL | Frame time terukur 1 mesin/1 seed/1 lokasi | Memori, loading, retry berulang, encounter lain, mesin lain |
| A24 | **PASS (dengan batas)** | Exe final dijalankan di luar editor tanpa Godot/MCP/Python/server: QA playthrough headless sampai ending (119,8 s sim); pack 1.393 entri bersih; ZIP final `90d2976` diekstrak ke path berspasi dan exe ber-jendela lolos 120,7 s sim; exe dari fresh clone lolos 118,3 s | Batas: jaringan dimatikan tidak diuji terpisah (game tidak memakai jaringan); hanya mesin pengembang |
| A25 | PARTIAL | ZIP rilis 23 file (exe, PLAY, VERSION, notices, lisensi); ZIP final `90d2976` diekstrak ke `tmp/Release Package Test/` dan exe ber-jendela lolos QA input 120,7 s sim; fresh clone `08d5702` pada mesin yang sama: import bersih, playthrough PASS, regresi 36.099/0, export dan exe clone lolos | **Hanya mesin pengembang.** Mesin anggota lain belum; crash import native intermiten sekali (tidak muncul lagi di 16 import) |

`PARTIAL` bukan kelulusan. A06, A07, A08, A12, A13, A14, A15, A17 dan A24 dicentang karena seluruh klausulnya punya bukti, dengan batas pada baris masing-masing. A25 tetap terbuka (fresh clone baru pada mesin yang sama). Kasus lain terbuka sampai bukti klausul lengkap tersimpan.

## Seed Matrix

Baseline QA: 20 seed berikut (daftar persis dari `terrain_validation.gd` mode `acceptance`). **DATA_PASS** berarti hanya validasi data layout (valid, tanpa fallback, flood fill, slope rute) yang lolos; **bukan** run penuh per seed (traversal fisik, objektif, boss, respawn belum dijalankan per seed, sehingga kolom objective tetap `NOT_RUN`). Rejected → fallback dicatat sebagai hasil tersendiri: tidak ada seed asli yang jatuh ke fallback; jalur fallback hanya diuji dengan layout invalid paksa (lihat Test Runs).

| Seed | Status | Akses/collision/modul | Objective/respawn/boss | Bukti/bug |
|---|---|---|---|---|
| 0 | DATA_PASS | valid=true, fallback=false, attempts=1, slope rute maks 8,00°, relief 7,84 m, flood_ok=true | NOT_RUN | [data_validation_acceptance.txt](evidence/terrain/data_validation_acceptance.txt) |
| 1 | DATA_PASS | valid=true, fallback=false, attempts=1, slope rute maks 8,66°, relief 7,92 m, flood_ok=true | NOT_RUN | idem |
| 2 | DATA_PASS | valid=true, fallback=false, attempts=1, slope rute maks 7,89°, relief 7,55 m, flood_ok=true | NOT_RUN | idem |
| 3 | DATA_PASS | valid=true, fallback=false, attempts=1, slope rute maks 7,95°, relief 8,21 m, flood_ok=true | NOT_RUN | idem |
| 4 | DATA_PASS | valid=true, fallback=false, attempts=1, slope rute maks 8,26°, relief 7,53 m, flood_ok=true | NOT_RUN | idem |
| 5 | DATA_PASS | valid=true, fallback=false, attempts=1, slope rute maks 7,17°, relief 8,11 m, flood_ok=true | NOT_RUN | idem |
| 11 | DATA_PASS | valid=true, fallback=false, attempts=1, slope rute maks 8,25°, relief 7,65 m, flood_ok=true | NOT_RUN | idem |
| 17 | DATA_PASS | valid=true, fallback=false, attempts=1, slope rute maks 7,76°, relief 7,88 m, flood_ok=true | NOT_RUN | idem |
| 23 | DATA_PASS | valid=true, fallback=false, attempts=1, slope rute maks 7,09°, relief 8,42 m, flood_ok=true | NOT_RUN | idem |
| 42 | DATA_PASS | valid=true, fallback=false, attempts=1, slope rute maks 7,64°, relief 9,05 m, flood_ok=true | NOT_RUN | idem |
| 64 | DATA_PASS | valid=true, fallback=false, attempts=1, slope rute maks 7,78°, relief 8,06 m, flood_ok=true | NOT_RUN | idem |
| 99 | DATA_PASS | valid=true, fallback=false, attempts=1, slope rute maks 8,58°, relief 7,35 m, flood_ok=true | NOT_RUN | idem |
| 123 | DATA_PASS | valid=true, fallback=false, attempts=1, slope rute maks 8,69°, relief 7,98 m, flood_ok=true | NOT_RUN | idem |
| 256 | DATA_PASS | valid=true, fallback=false, attempts=1, slope rute maks 7,67°, relief 8,14 m, flood_ok=true | NOT_RUN | idem |
| 512 | DATA_PASS | valid=true, fallback=false, attempts=1, slope rute maks 9,40°, relief 8,12 m, flood_ok=true | NOT_RUN | idem |
| 777 | DATA_PASS | valid=true, fallback=false, attempts=1, slope rute maks 7,20°, relief 7,31 m, flood_ok=true | NOT_RUN | idem |
| 1024 | DATA_PASS | valid=true, fallback=false, attempts=1, slope rute maks 7,47°, relief 9,78 m, flood_ok=true | NOT_RUN | idem |
| 2048 | DATA_PASS | valid=true, fallback=false, attempts=1, slope rute maks 7,49°, relief 7,72 m, flood_ok=true | NOT_RUN | idem |
| 4096 | DATA_PASS | valid=true, fallback=false, attempts=1, slope rute maks 7,77°, relief 6,76 m, flood_ok=true | NOT_RUN | idem |
| 20261117 | DATA_PASS | valid=true, fallback=false, attempts=1, slope rute maks 8,29°, relief 7,52 m, flood_ok=true | NOT_RUN | idem |

## Test Runs

Hanya run yang benar-benar dilakukan dan tersimpan sebagai log/gambar di repo, atau dilaporkan owner modul (ditandai **dilaporkan**), dicatat di sini. Tiga jenis bukti dibedakan: **harness teleport/state** (memeriksa data dan state, bukan gerak/feel), **input playthrough nyata** (hanya event input pemain), dan **pengukuran visual/performa**. Semua pada Godot 4.7.2 Compatibility, Windows, AMD Radeon RX 5500M. Tidak ada run di mesin anggota lain, gamepad fisik, build export, maupun penilaian subjektif.

| Tanggal | Case IDs | Commit/build | Scene/seed | Mesin/input/resolusi | Hasil aktual/bukti | Bug/PIC |
|---|---|---|---|---|---|---|
| 2026-11-22 | A20 (sebagian), A21 (sebagian) | working tree sesudah `14457ad` | `island_terrain.gd`; 20 seed checklist, prosedural | headless, tanpa input | **Harness data.** 20/20 `valid=true`, `fallback=false`, `attempts=1`; 20/20 heightfield berbeda; flood fill OK. Seed 4242 dua kali identik; mode non-prosedural mengabaikan seed (baseline `20261122`); seed dekorasi tidak mengubah terrain/rute; layout invalid paksa → 5 percobaan (4 + fallback) lalu fallback baseline valid. [data_validation_acceptance.txt](evidence/terrain/data_validation_acceptance.txt). Perintah: `godot --headless --fixed-fps 60 --path . --script res://scripts/tests/terrain_validation.gd -- acceptance` | Hanya data per seed; bukan run penuh per seed |
| 2026-11-22 | A03 (sebagian), A20 (sebagian) | working tree | layout baseline, seed `20261122` | headless; pemain nyata (rig `melee_lab`) dengan input W relatif kamera, tanpa teleport setelah start | **Traversal fisik.** 16/16 rute (8 rute × dua arah: spawn↔Pilar, spawn↔Energi, spawn↔Puncak, Pilar↔Puncak, Energi↔Puncak, Puncak↔Boss, Energi↔Boss, spur viewpoint) `ok`, tanpa frame melayang; apex lompat 1,37 m. [traversal.txt](evidence/terrain/traversal.txt). Perintah: `... terrain_validation.gd -- traverse` | — |
| 2026-11-22 | A20 (sebagian) | tata letak lama (sebelum perubahan terrain terakhir) | seed prosedural 404 dan 5555 | idem | **Historis.** Traversal 16/16 `ok`: [seed 404](evidence/terrain/traversal_seed_404.txt), [seed 5555](evidence/terrain/traversal_seed_5555.txt). Log mencatat `probe_collision max_error` 2,59 m; penyebabnya sudah didiagnosis (tinggi dek dermaga vs tinggi terrain yang diharapkan) dan dikoreksi sehingga maksimum ±0,03 m. Log lama ini tidak diulang dan bukan isu aktif. Perintah: `... terrain_validation.gd -- traverse 5555` | — |
| 2026-11-22 | A11–A19, A20–A21 (sebagian) | working tree final | `island_game.tscn`, seed `20261122` non-prosedural; `--seeds-full` memakai matriks seed | headless `--fixed-fps 60`; **pemain di-teleport** dekat objektif, `Interactor` nyata + event aksi `interact` | **Harness state/teleport, bukan playthrough.** Run `island_regression.gd -- --seeds-full` lolos fungsional (36.099 check, 0 gagal, ±147 detik); peringatan stderr yang muncul diperbaiki tanpa disembunyikan; hasil akhir pada `6269278` ada di baris regresi terpisah di bawah. Snapshot 70/45/5 dipulihkan persis pada dua retry, tiga serangan boss diuji dasar dan block, 64 kombinasi Jalur Energi vs model BFS independen. Perintah regresi (headless, masih memakai `--script`): `godot --headless --fixed-fps 60 --path . --script res://scripts/tests/island_regression.gd` (opsi `-- --only=symbol,energy,artifacts,boss,summit,newrun,seeds`, `--seeds-full`) | — |
| 2026-11-22 | A20 (sebagian) | working tree setelah perubahan terrain | `island_terrain.gd` | headless | Anchor puncak −50 memakai footprint persegi panjang dan arena boss rata pada AABB penuh. 20 seed acceptance **data** dijalankan ulang: lolos; traversal baseline 16/16 sesudah perubahan. Bukan run penuh per seed | — |
| 2026-11-22 | A01 (parsial), A03–A10, A13, A17–A19 | working tree final | `island_game.tscn`, `start_in_menu=false` | **Jendela nyata 1280×720 Compatibility**, hanya event input pemain (key/mouse dari InputMap). Tanpa teleport, state-hack, AI dimatikan, atau `time_scale` | **Input playthrough nyata penuh.** Run akhir mencapai ending dalam 120,6 detik simulasi (124,38 detik wall), nol kematian, HP akhir 100, potion tersisa 4. Run headless sebelumnya: 3/3 mencapai ending (±117 detik sim). Urutan: potion → Pilar Simbol → artefak → Jalur Puncak + lompat + tuas jembatan → Jalur Energi → tiga socket → altar → boss → gerbang → dermaga. RNG serangan boss tidak berbenih. Perintah lama `--script island_playthrough.gd` **usang** (exe rilis tidak mendukung `--script`); gantinya mode QA bawaan game (`-- --qa-playthrough`, perintah pada baris exe rilis di bawah). Alur pemain normal tanpa UI debug | Bukan bukti kenyamanan kontrol, audio, atau perangkat fisik |
| 2026-11-22 | A23 (sebagian) | working tree | `island_game.tscn`, seed 42, pemain di gerbang | jendela nyata 1280×720, vsync 60 Hz, satu proses Godot lain idle | **Performa.** Median frame wall 16,65 ms, p95 17,27 ms (terkunci vsync 60 fps); render CPU 0,85 ms, GPU 3,27 ms; 584 draw call; ±586 ribu primitif. Vsync mati: median 2,09 ms. Angka `TIME_PROCESS` 68 ms **dibuang** karena memuat tunggu vsync dan beban proses lain. [perf_diagnosis.txt](evidence/terrain/perf_diagnosis.txt). Belum: memori, loading, retry berulang, mesin lain | — |
| 2026-11-22 | A22 (sebagian) | working tree final | `island_game.tscn` | jendela nyata 1280×720 | Screenshot: [menu](evidence/presentation-1-menu.png), [intro](evidence/presentation-2-intro.png), [HUD](evidence/presentation-3-hud.png), [jeda](evidence/presentation-4-pause.png), [preferensi](evidence/presentation-5-prefs.png), [selesai](evidence/presentation-6-completion.png), serta `objectives-*.png`. `island-spawn/energy/gate.png` ditimpa ulang dan dilihat parent: kompas tidak lagi bertabrakan, kristal energi berskala normal, pendekatan gerbang jelas. Screenshot ending, artefak puncak dan wake juga dilihat parent. Pemeriksaan visual agen, bukan persetujuan pengguna | — |
| 2026-11-22 | A24 (riwayat) | source `6269278` | `island_game.tscn` pada exe hasil export | exe rilis headless `--fixed-fps 60 -- --qa-playthrough`, hanya input pemain | Pass awal pada build `6269278`: ending 119,8 detik simulasi, nol kematian, HP 100, potion 4, tanpa error/leak; bridge dan underpass tanpa workaround drop; pack 1.391 entri bersih. Digantikan oleh baris build `90d2976` di bawah | — |
| 2026-11-22 | A11–A21 (sebagian) | `6269278` | regresi `--seeds-full` dan `--only=seeds` | headless | Run penuh: 36.099 check, 0 gagal, tetapi 9 peringatan objek + 1 resource yang seluruhnya ditelusuri ke runner yang lupa `free` terrain inline (bukan game); diperbaiki. Rerun seeds-only: 34.896 check, bersih, ±73 detik | — |
| 2026-11-22 | A06, A07, A08, A13 | `90d2976` (`scripts/tests/combat_edge_regression.gd`) | `island_game.tscn`, `start_in_menu=false` | headless `--fixed-fps 60`; aksi pemain berupa InputEvent nyata; pemain di-teleport, AI musuh dimatikan, HP/stamina/potion diset hanya sebagai kondisi awal; `receive_damage`, proyektil dan boss nyata | **Regresi tepi tempur: 248 check, 0 gagal.** Jadwal dan interupsi potion (hit, dodge, block ditahan, jeda), batas i-frame 0,18 s untuk melee/proyektil/boss, ambang stamina 25 dan stamina patah/ulang block, pembersihan state saat mati (attack, potion, dodge, interaksi, telegraph). Perintah: `godot --headless --fixed-fps 60 --path . --script res://scripts/tests/combat_edge_regression.gd` (opsi `-- --only=potion,schedule,iframes,projectile,boss,stamina,death`) | Bukan bukti animasi/UI, AI musuh, atau gerak berbasis input |
| 2026-11-22 | A24, A25 (sebagian) | source `90d2976`; exe `the-lost-island.exe` (162.260.360 byte, sha256 `ff80cd44fe42c9c4ff6e9c0ca0fca42be3b5e6dd691d1397b56f58cf511b8d18`); ZIP `exports/the-lost-island-windows-90d2976.zip` (85.098.550 byte, 23 file, sha256 `c61c39d371b58aeab2e7b6f95836b04dc2f5e16cf9fdb732214ac0d4594e5eed`), tidak di-commit | `island_game.tscn` | Windows, RX 5500M; exe di luar editor tanpa Godot/MCP/Python/server | **Exe final: QA playthrough headless PASS, ending 119,8 detik simulasi.** Audit paket: 1.393 entri, bersih (tanpa FBX/Mixamo mentah, private, docs, addons, tools, tmp). **ZIP final diekstrak ke path berspasi; exe ber-jendela lolos QA input 120,7 detik simulasi.** **Fresh clone jarak jauh `08d5702`** (mesin yang sama): import bersih, playthrough input penuh di editor PASS 120,1 detik, regresi penuh 36.099/0 gagal, export, exe hasil clone lolos QA 118,3 detik. Perintah exe: `<game>.exe --headless --fixed-fps 60 -- --qa-playthrough` (tanpa `--headless` untuk run ber-jendela) | Jaringan dimatikan tidak diuji terpisah; mesin anggota lain belum; fresh clone hanya pada mesin pengembang |
| 2026-11-22 | A25 (catatan) | fresh clone jarak jauh | editor, import pertama | Windows | **Satu crash native import pertama** (`0xc0000005`, offset `0x530666f` di `godot.exe`, saat reimport font) tidak muncul lagi pada 16 import bersih berikutnya. Dicatat sebagai intermiten yang diketahui: ulangi import sekali. Export memerlukan `mkdir -p exports/windows` terlebih dahulu (Godot tidak membuat folder output) | Intermiten, tidak direproduksi |
| 2026-11-23 | S01–S04 (parsial data), A20 (parsial) | working tree uncommitted, belum ada build baru | layout data 16 seed; terrain seed 42/777/20261117 (sebelum resume); suite regresi save | headless; harness data/state, bukan playthrough | **Fakta dilaporkan parent, log belum disimpan di repo:** layout data 16 seed lolos; terrain 42/777/20261117 lolos sebelum resume; regresi save 82 check, 4 suite, 0 gagal. Traversal dinamis, playthrough, UI/integrasi dan export `exports/island-one/the-lost-island.exe` belum dilaporkan; tidak ada hash. | Pending |
| 2026-11-25 | S01–S04, S06, A06, A09, A18, A19, A20 (data+traversal), A24 (EXE baru) — klausul agen; klausul manusia terbuka | working tree uncommitted; EXE `exports/island-one/the-lost-island.exe` SHA-256 `81ed42e9f85ed5754a575a14b3da407549cddacde5ee07b1ee9f72b382364449`; commit: milestone Pulau 1 pada `main` (lihat riwayat Git) | layout 16 seed; `--seeds-full`; terrain 20 seed; traversal; shutdown; playthrough dirender seed 42; **EXE seed 42** | harness + jendela dirender + EXE headless, input pemain nyata | **Dilaporkan parent; log lokal `tmp/island-final/`; ringkasan portabel `evidence/release/island-one-final.txt`.** save 82/0; layout 16 seed 0 gagal; completion 384/0; `--seeds-full` 37.620/0; `enemy_pattern` 72/0; `boss_pattern` 122/0; `combat_edge` 269/0 (guard tercakup); traversal `all_ok`, 91 collision/0 terlewat, apex 1,370 m; terrain 20 seed PASS tanpa leak; shutdown pause 43/0, shutdown-menu 36/0, window 38/0, source `--quit-after 5 -- --qa-no-save` exit 0 tanpa error leak. **Playthrough dirender (sumber) seed 42 RESULT PASS 229,9 s sim:** 4 kill, boss attempt 1, 2 kematian, 3 artefak, kedua puzzle, shortcut, boss fase 2, completion dermaga. **EXE `--headless --fixed-fps 60 -- --qa-playthrough --seed 42` RESULT PASS 200,4 s sim:** 3 kill, boss attempt 1, 0 kematian, 3 artefak, kedua puzzle + shortcut + gerbang + ending dermaga, tanpa SCRIPT ERROR/leak/resource error, exit 0 (variasi normal; dicatat terpisah dari run sumber). Kotak A-case **tidak dicentang** (klausul manual: gamepad fisik, audio/kesulitan subjektif, komputer lain; A25 tetap parsial) | Hanya mesin pengembang; manual QA terbuka |

Path Godot `C:/Godot/godot.exe` pada header skrip hanyalah contoh mesin pengembang.

Template bug:

```text
Case ID / judul:
Commit/build / seed / perangkat:
Langkah reproduksi:
Hasil yang diharapkan:
Hasil aktual:
Frekuensi / severity / apakah menghambat progres:
Log atau screenshot:
PIC / perbaikan / hasil retest:
```
