# Riset Pengganti Boss — Golem Batu Bulky (1 Desember 2026)

Tujuan: mengganti Rock Golem BlendSwap (Joseph George, 28 bone, siluet ramping; lihat [ASSET_DOWNLOADS](ASSET_DOWNLOADS.md)) dengan siluet batu yang lebih besar di bahu dan lengan bawah. Model harus boleh didistribusikan di repository publik dan build Windows. Temuan berasal dari halaman asli pembuat/toko dan metadata publik Sketchfab. `UNKNOWN` berarti belum terbukti.

## Rekomendasi

**Stan — The Golem (Shyr, itch.io, CC0).** Halaman: <https://shyr.itch.io/stan-the-golem>

- Bentuk `[OBSERVED]`: blok batu faset sangat besar pada bahu, lengan atas dan lengan bawah (masing-masing hampir selebar torso), dada V-shape, kepala kotak kecil, kaki ramping. Inilah satu-satunya kandidat gratis-redistributable yang massa lengannya jelas lebih besar daripada Rock Golem lama. Kaki jauh lebih kurus daripada lengan, jadi silhouette atas-berat (bukan seluruh badan tambun).
- Lisensi `[OBSERVED]`: metadata halaman "Asset license: Creative Commons Zero v1.0 Universal"; teks halaman "License CC0 — free for personal and commercial use, modification allowed". Penanda "No generative AI was used". Tidak ada atribusi wajib. Belum ada file lisensi terpisah yang dibaca di dalam arsip; simpan salinan teks halaman itch ke repository seperti `BLENDSWAP_LICENSE.txt`.
- Rig/animasi `[OBSERVED]` dari deskripsi pembuat: fully rigged, loop sudah dikonfigurasi untuk Godot/Unity/Unreal; klip Idle, Walk, Rock Drops (batu jatuh dari langit), Earthquake (ledakan ke tanah), Take Damage, Death. Nama bone, jumlah bone dan nama clip di FBX `[UNKNOWN]` sampai file dibuka. Tidak ada Wake, Sweep, Charge; Rock Drops/Earthquake dapat dipakai sebagai referensi slam.
- File `[OBSERVED]`: dua upload: **"STAN The Golem - IK" 27 MB** (tanpa harga minimum; gratis) dan **"STAN The Golem - Blend File" 1,4 MB** (harga minimum USD 1; tidak muncul pada daftar unduhan gratis). Probe 16 byte pertama (Range) pada presigned URL: `Content-Disposition: Golem2.fbx`, 29.273.548 byte, header `Kaydara FBX Binary` (FBX biner). Main mengonfirmasi hasil yang sama lewat browser. Deskripsi menyebut format FBX/.blend.
- Gaya tekstur `[OBSERVED]`: texture batu abu-abu bernoda (marmer/granit) pada tiap blok, bukan warna datar KayKit; geometri faset low-poly. Perlu material recolor beige/turquoise atau tekstur diganti warna datar; belum ada inti energi/kristal.
- Jumlah triangle `[UNKNOWN]`.

**Alur unduh tanpa login/pembayaran (diverifikasi pada halaman produk).** itch.io tidak menyediakan URL file publik permanen; tautan CDN berupa presigned URL kedaluwarsa 60 detik (jangan simpan di dokumen). Alur yang sah:

1. Buka `https://shyr.itch.io/stan-the-golem` → "Download Now" → halaman `/purchase` → klik **"No thanks, just take me to the downloads"** (harga minimum USD 0, "Name your own price").
2. Halaman unduhan `https://shyr.itch.io/stan-the-golem/download/<key>` menampilkan satu file gratis "STAN The Golem - IK" → klik **Download**.
3. Unduhan resmi menghasilkan `Golem2.fbx` (SHA-256 `2ad88bb71def139bef2dd98fc81f0998b0b74f3e9bd4061eb7c05e655c9660ac`). Tidak perlu pembayaran atau akun; hanya GLB yang diadaptasi untuk game yang dimasukkan ke repo.

Atribusi: tidak diwajibkan; tetap dicantumkan sukarela ("Stan — The Golem by Shyr, CC0").

## Perbandingan kandidat

| # | Kandidat | Sumber asli | Lisensi | Format / rig / animasi | Bentuk (dilihat) | Keputusan |
|---|---|---|---|---|---|---|
| 1 | **Stan — The Golem** (Shyr) | [itch](https://shyr.itch.io/stan-the-golem), [cover](https://img.itch.zone/aW1nLzMwMjc3MTc4LnBuZw==/original/LPuJ3N.png), [shot](https://img.itch.zone/aW1hZ2UvNDU2MjIzNC8zMDI3NzE4My5wbmc=/original/YmXr08.png), [parts](https://img.itch.zone/aW1hZ2UvNDU2MjIzNC8zMDI3NzE4Mi5wbmc=/original/ruGi5s.png) | **CC0**, no-AI | FBX 27–29 MB (gratis), .blend (USD 1); rigged; 6 klip (idle, walk, rock drops, earthquake, damage, death) | Bahu/lengan sangat besar, blok batu bersudut, kaki ramping; tekstur batu abu-abu | **Utama** |
| 2 | **Lowpoly golem** (inoii) | [Sketchfab](https://sketchfab.com/3d-models/lowpoly-golem-0b3203f0338548d4b93f76197939172a) | CC-BY 4.0 | 3.404 tri, 1.788 vertex, 2 material, tanpa tekstur gambar; 1 animasi (walk Mixamo); rig `[UNKNOWN]` | Bahu icosahedron raksasa, kaki besar, lengan blok, mata dan kristal merah; flat-shaded, paling dekat gaya KayKit; [thumbnail](https://media.sketchfab.com/models/0b3203f0338548d4b93f76197939172a/thumbnails/b454483ec0a34ae4a8e2f3f2726785a3/758f48d2fa514c68890f532f825ca9ce.jpeg) | **Cadangan terbaik** bila pembuatan ulang bentuk masih diinginkan; unduh Sketchfab butuh akun pengguna `[INFERENCE]`; animasi Mixamo di dalamnya perlu diperiksa sebelum masuk repo |
| 3 | **Low Poly Rock Golem** (Dwight / RNA-Studio) | [Sketchfab](https://sketchfab.com/3d-models/low-poly-rock-golem-f523dae018ef41368bba6d105e598c57) | CC-BY 4.0 | 4.122 tri, 2.171 vertex, 1 tekstur, 1 material; **5 animasi**; dipublikasikan 2020 | Kepala besar, torso gelap, tangan/kaki batu raksasa dengan retakan cyan; [thumbnail](https://media.sketchfab.com/models/f523dae018ef41368bba6d105e598c57/thumbnails/fd6b8e30d5a0456a9b2bf3e77af39542/7d96e8ca8ba2447c9b39dc417415bf70.jpeg). Lengan atas dan badan gelap tipis; hanya kepalan besar | Alternatif; retakan turquoise cocok dengan inti energi; nama klip `[UNKNOWN]` |
| 4 | **Low Poly Stone Golem** (RENDERIA) | [Sketchfab](https://sketchfab.com/3d-models/low-poly-stone-golem-d9544581b5f9450f820274d46345ca48) | CC-BY 4.0 | 9.048 tri, 4.526 vertex, 3 tekstur; 0 animasi; FBX paket | Paling tambun (bongkahan bulat raksasa pada bahu, lengan, kaki), batu bertekstur painterly hijau-ungu pada preview ([thumbnail](https://media.sketchfab.com/models/d9544581b5f9450f820274d46345ca48/thumbnails/8e64eb4d27ff4a0cb75a305dc1b0e88a/3d480022dc204adb8821f4077991009f.jpeg)); rig tidak ada `[INFERENCE]` | Bentuk terbaik, tetapi 9k tri dan tekstur painterly menyimpang dari KayKit; perlu rig sendiri |
| 5 | **Golem** (joney_lol) | [Poly Pizza](https://poly.pizza/m/aqrX9Hly1W) | **CC-BY 3.0** | GLB publik 41.328 byte <https://static.poly.pizza/58e9a658-1e95-474d-bf69-abfdb0b3e79a.glb> (HTTP 200, diverifikasi HEAD); 1.252 tri; **tidak animated**; OBJ/GLTF | Kepalan besar tetapi makhluk hitam-ungu bertanduk dengan mata putih dan lengan tipis, tidak terbaca sebagai batu ([preview](https://static.poly.pizza/58e9a658-1e95-474d-bf69-abfdb0b3e79a.jpg)); tag "minion" | Ditolak: bukan golem batu, tanpa rig |

## Ditolak atau tidak aman untuk repository publik

| Kandidat | Alasan (sumber) |
|---|---|
| [Stone Sentinel 110 animations](https://g4g-assets.itch.io/stone-sentinel-110-animations) (G4G) | Terlihat paling cocok (paket Godot 4.7.2, 24 bone), tetapi lisensi: "Standalone resale, redistribution, sublicensing … prohibited"; AI-assisted. Tidak boleh masuk repo publik. |
| [LOWPO Golem](https://standout7.itch.io/lowpo-golem) | Larangan redistribusi vs metadata CC0 bertentangan (lihat [ASSET_ECOSYSTEM_AUDIT](ASSET_ECOSYSTEM_AUDIT.md)). |
| [Fantasy Earth Golem](https://ghuin-arts.itch.io/fantasy-earth-golem) (Ghuin_Arts) | "PLEASE DO NOT resell or redistribute AS A GAME ASSET"; hanya idle/run/attack/die; bukan CC. |
| Sketchfab "Free Standard" ([Carvalho](https://sketchfab.com/3d-models/low-poly-animated-simple-golem-50f12e6008dc464c8469c9bc7e6629f1), [Mason](https://sketchfab.com/3d-models/rigged-golem-391087ae27414f6a9778e68460f8eac6)) | Lisensi Sketchfab Standard (API), bukan CC; tidak untuk repo publik. |
| [Ice Golem JustTheFool](https://sketchfab.com/3d-models/low-poly-ice-golem-game-ready-stylized-boss-fea8915f81ff49c09811adeb097d0980) | CC BY-NC (API). |
| [Golem Rigged FourthGreen](https://sketchfab.com/3d-models/golem-rigged-d10636462a4643898cf9b139b322d271) | CC-BY 4.0, 1 animasi, 4.952 tri, tetapi bagian terpisah, tekstur batu realistik dan kepala cartoon; bentuk gemuk tetapi kurang sesuai. Tidak dipilih. |
| OpenGameArt [Fire/Ice/Stone Golem](https://opengameart.org/content/fireicestone-golem) dan [Rock Golem](https://opengameart.org/content/rock-golem) | CC-BY 3.0 atau CC-BY-SA 3.0; duri tajam, tekstur realistik gelap, 31/11 MB `.blend`; bentuk kasar tidak serasi KayKit; SA berisiko viral jika dipilih. |
| OpenGameArt [Elemental Golem](https://opengameart.org/content/elemental-golem) | CC-BY 3.0; rig "poorly constructed"; high-poly sculpt. |
| [Goleling Evolved](https://poly.pizza/m/iHEuXiH6Aj) (Quaternius) | GLB publik tersedia dan model ditandai CC0 pada halaman model serta [paket sumber](https://quaternius.com/packs/ultimatemonsters.html). Tidak dipilih; Stan diprioritaskan karena blok batu dan massa bahu/lengan lebih dekat dengan rancangan boss. |
| Kenney, KayKit | Tidak ada golem batu gratis. KayKit Frost Golem (Series 5, USD 19,99, CC0) dan Skeleton Golem (Extra USD 7,95) sudah dinilai di [ASSET_GAP_CHARACTERS](ASSET_GAP_CHARACTERS.md); tidak dibeli. |
| CGTrader/3DExport "Stone Golem" gratis | Lisensi situs bukan CC dan tidak diperiksa; model tidak boleh disalin ke repo publik tanpa lisensi redistribusi eksplisit. |
| Sloyd "Stone Golem" (VoxelForge, CC BY 4.0) | Dihasilkan AI, bertag Half-Orc; tidak dilihat; tidak diprioritaskan. |
| [Stone Golem](https://grab3d.com/models/creatures/stone-golem/) (Grab3D) | Proporsi lebar dan inti cyan cocok, tetapi versi ringan masih 399.999 triangle. AI-assisted menurut [lisensi paket](https://grab3d.com/dl/stone-golem/LICENSE.txt); bukan pilihan low-poly untuk renderer ini. |
| [Pok](https://opengameart.org/content/pok) (Teh_Bucket) | CC0, rigged, 32 ribu triangle menurut pembuat. Tekstur batu memerlukan pemasangan ulang pada `.blend`. Stan lebih dekat ke arah blok faset sederhana. |

## Catatan integrasi

- `assets/third_party/shyr/stan-golem/stan_guardian.glb` dipakai oleh kedua penjaga. Model akhir berisi 580 triangle: geometri Stan dengan kaki diperlebar, ditambah mata baru. Nama dan rotasi rest pose rig Rock Golem 28 bone dipertahankan; posisi bahu, lengan, dan kepala disesuaikan ke bentuk Stan. Material batu, urat bercahaya dan inti fase berasal dari game.
- Klip ditulis di `scripts/boss/golem_animations.gd`. Build tidak memuat FBX mentah, tekstur asli atau klip animasi Stan; timing, hitbox, batas fase dan peringatan serangan tetap memakai konfigurasi encounter.
- Jika kelak CC-BY (inoii/Dwight/RENDERIA) dipilih: catat nama pembuat dan tautan sumber di credits dalam game, ketahui bahwa Sketchfab mewajibkan akun untuk unduhan `[INFERENCE]`.
