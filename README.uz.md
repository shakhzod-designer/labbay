<p align="center">
  <img src="Labbay/Resources/Assets.xcassets/AppIcon.appiconset/icon_128x128@2x.png" width="128" height="128" alt="Labbay belgisi">
</p>

<h1 align="center">Labbay</h1>

<p align="center">
  macOS uchun ovoz bilan matn yozish: o'zbekcha, inglizcha va ruscha, hatto bitta gapda.<br>
  Tugmani bosib turing, gapiring, qo'yib yuboring: matn kursor turgan joyga yoziladi. Hammasi Mac'ingizning o'zida ishlaydi.
</p>

<p align="center">
  <a href="README.md">English</a> · <b>O'zbekcha</b>
</p>

<p align="center">
  <img src="docs/capsule.png" width="720" alt="Labbay kapsulasi: tinglayotganda, tanib olayotganda va matn yozilganda">
</p>

Labbay dilkhushvakhabov yaratgan [Gapir](https://github.com/dilkhushvakhabov/gapir) asosida
qurilgan, uning commit'lari shu repo tarixida saqlangan. Bu alohida loyiha: xatolarni o'sha yerga
emas, shu yerga yozing.

## Gapir'ga nima qo'shildi

- **Tilni o'zi aniqlaydi.** O'zbekcha, inglizcha yoki ruscha gapiring, tugma bitta.
- **Aralash nutq.** O'zbekcha gap ichidagi inglizcha va ruscha so'zlar ham yoziladi. Inglizcha
  yaxshi ishlaydi, ruscha hali zaif: [raqamlar](README.md#how-it-is-put-together) (inglizcha).
- **Eski lotin imlosi.** Matn `o' g' sh ch` bilan chiqadi, xohlasangiz `ö ğ ş ç` bilan.
- **Musiqa sifati buzilmaydi.** Bluetooth naushnikda ovoz Mac'ning o'z mikrofonidan yoziladi.
- **Yangi interfeys** va beshta rang.
- **Xcode'siz yig'iladi.**

<p align="center">
  <img src="docs/settings-uz.png" width="640" alt="Sozlamalar: Diktovka">
</p>

## O'rnatish

Tayyor fayl hali yo'q, ilovani o'zingiz yig'asiz. Apple Silicon protsessorli Mac, macOS 14 yoki
undan yangisi, Apple Command Line Tools va [Rust](https://rustup.rs) kerak.

```sh
xcode-select --install          # Command Line Tools o'rnatilmagan bo'lsa
git clone --recurse-submodules https://github.com/shakhzod-designer/labbay.git
cd labbay
scripts/build-clt.sh
cp -R dist/Labbay.app /Applications/
open /Applications/Labbay.app
```

Birinchi ochilganda ilova ruxsatlarni so'raydi va o'zbekcha modelni yuklab oladi. Inglizcha-ruscha
model va til aniqlagich orqa fonda yuklanadi, jami 80 MB atrofida.

## Ishlatish

1. **O'ng Option** tugmasini bosib turing. Ekran pastida kapsula paydo bo'ladi. Mikrofon faqat
   tugma bosib turilganda ochiq.
2. Gapiring. Tanilgan matn kapsulada ko'rinib boradi.
3. Tugmani qo'yib yuboring. Butun yozuv yana bir marta taniladi va matn faol ilovaga yoziladi.

Esc yozuvni bekor qiladi. Tugma, kapsula joyi, tillar, imlo va rang menyu satridagi belgidan
ochiladigan Sozlamalarda.

## Ruxsatlar va maxfiylik

| Ruxsat | Nima uchun |
| --- | --- |
| Mikrofon | Tugma bosib turilganda ovozni yozish |
| Accessibility | Matnni yozish va tezkor tugmani eshitish |
| Input Monitoring | Faqat Accessibility berilganda ham tugma sezilmasa |

Ovoz hech qayerga yuborilmaydi va diskka saqlanmaydi, analitika yo'q. Internet faqat modellarni
yuklash va kuniga bir marta yangi versiyani tekshirish uchun kerak, tekshiruvni Sozlamalar › Ilova
bo'limida o'chirsa bo'ladi.

## Hissa qo'shish

Xato haqidagi xabarlar va pull request'lar xush kelibsiz: [CONTRIBUTING.md](CONTRIBUTING.md)
(inglizcha). O'zgarishlar [CHANGELOG.md](CHANGELOG.md) faylida.

## Litsenziya

Copyright © 2026 dilkhushvakhabov (Gapir).<br>
Copyright © 2026 shakhzod-designer (Labbay'dagi o'zgarishlar, 2026-yil dekabridan).

Labbay ham Gapir kabi erkin dastur: **GNU General Public License 3-versiyasi yoki undan
keyingisi**, [LICENSE](LICENSE) fayliga qarang. Hech qanday kafolat berilmaydi.

Nutqni dkaraush yaratgan [tinyasr](https://github.com/dkaraush/tinyasr) taniydi, tilni uning
[tinylid](https://github.com/dkaraush/tinylid) kutubxonasi aniqlaydi. O'zbekcha model
[kotib.ai](https://kotib.ai/) bilan hamkorlikda o'qitilgan. Ovoz faolligini
[Silero VAD](https://github.com/snakers4/silero-vad) (MIT) aniqlaydi. Modellar asosan
[YODAS v3](https://huggingface.co/datasets/espnet/yodas3) (CC BY 3.0) ma'lumotlarida o'qitilgan.
