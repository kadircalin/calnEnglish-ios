calnEnglish iPhone Uygulaması (.IPA) — Mac Olmadan Kurulum Rehberi
==================================================================

Bu paket, calnEnglish web uygulamasını (https://dancing-gelato-dc5ef6.netlify.app/)
gerçek bir yerel iOS uygulamasına (.ipa) çevirir.

Ne Avantaj Sağlar?
------------------
1. iPhone sessiz moddayken tüm seslendirmeler sorunsuz çalışır (native AVAudioSession).
2. Dinamik Ada'daki rahatsız edici ses/hoparlör ikonu (🔊 ......) ÇIKMAZ (.mixWithOthers).
3. Safari çubuğu olmadan tam ekran, hızlı ve yerel uygulama hissi verir.
4. Netlify'a yeni güncelleme attığında iPhone uygulamasını yeniden derlemen gerekmez;
   her zaman canlı Netlify sürümünü açar.

ADIM 1 — Mac Olmadan .IPA Dosyasını Üret (Ücretsiz, 2 Dakika)
-------------------------------------------------------------
1. https://github.com adresine girip ücretsiz hesap aç (veya giriş yap).
2. Sağ üstten "+" -> "New repository" tıkla.
   - Repository name: calnEnglish-ios
   - Public (veya Private) seç -> "Create repository" tıkla.
3. Bu ZIP'i bilgisayarda bir klasöre çıkar.
4. GitHub'da oluşturduğun repoya klasördeki TÜM dosya ve klasörleri yükle:
   - project.yml
   - Sources/ (içindeki tüm dosyalarla birlikte)
   - .github/workflows/build-ipa.yml  (ÖNEMLİ: Gizli .github klasörünü unutma!)
   (İpucu: Git yüklüyse klasörde terminal açıp şu komutlarla tek seferde atabilirsin:
     git init
     git add .
     git commit -m "calnEnglish iOS"
     git branch -M main
     git remote add origin https://github.com/KULLANICI_ADIN/calnEnglish-ios.git
     git push -u origin main
   )
5. GitHub'da üst menüden "Actions" sekmesine tıkla.
6. "Build calnEnglish iOS IPA" otomatik çalışacak (çalışmazsa sağdan "Run workflow" tıkla).
7. Yaklaşık 2 dakika sonra yeşil tik çıktığında o kayda tıkla, en alttaki "Artifacts"
   bölümünden "calnEnglish-ipa" dosyasını indir ve içinden "calnEnglish.ipa" dosyasını çıkar.

ADIM 2 — .IPA Dosyasını iPhone'a Kurma (En Kolay 2 Yol)
-------------------------------------------------------
Yol A — Sideloadly (Windows/Mac PC ile en hızlı yol):
1. PC'ye https://sideloadly.io adresinden Sideloadly indirip kur.
2. iPhone'u USB kablosuyla PC'ye bağla ("Bu bilgisayara güven" onayla).
3. Sideloadly'yi aç, "calnEnglish.ipa" dosyasını sürükleyip bırak.
4. Apple ID e-postanı yazıp "Start" butonuna bas.
5. iPhone'da: Ayarlar -> Genel -> VPN ve Aygıt Yönetimi -> Apple ID'ne tıkla -> "Güven" de.
   (iOS 16+ için Ayarlar -> Gizlilik ve Güvenlik -> Geliştirici Modu açık olmalı.)

Yol B — SideStore (İlk kurulumdan sonra PC olmadan Wi-Fi'dan yenileme):
1. https://sidestore.io rehberiyle SideStore'u bir kez iPhone'a kur.
2. "calnEnglish.ipa" dosyasını iPhone Dosyalar uygulamasına at ve SideStore içinden "+" ile yükle.
3. Haftada 1 kez PC'ye bağlamadan sadece Wi-Fi üzerinden tek dokunuşla süresini yenileyebilirsin.
