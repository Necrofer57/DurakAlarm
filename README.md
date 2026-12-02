<div align="center">
  <img src="DurakAlarm/Assets.xcassets/AppIcon.appiconset/AppIcon.png" alt="DurakAlarm App Icon" width="104" style="border-radius: 22px;" />
  <h1>DurakAlarm</h1>
  <p><strong>Toplu taşımada uyurken durağınızı kaçırmamanız için %100 cihaz içi çalışan iOS konum alarmı.</strong></p>
  <p><em>A privacy-first iOS transit wake-up alarm built with SwiftUI, MapKit, CoreLocation, and AlarmKit.</em></p>

  <p>
    <img src="https://img.shields.io/badge/iOS-17.0%2B-007AFF?style=flat-square&logo=apple&logoColor=white" alt="iOS 17.0+" />
    <img src="https://img.shields.io/badge/SwiftUI-Observation-F05138?style=flat-square&logo=swift&logoColor=white" alt="SwiftUI" />
    <img src="https://img.shields.io/badge/Privacy-100%25%20On--Device-2ea44f?style=flat-square" alt="Privacy: 100% On-Device" />
    <img src="https://img.shields.io/badge/vbsec-PASS-2ea44f?style=flat-square" alt="vbsec: PASS" />
    <a href="./LICENSE"><img src="https://img.shields.io/badge/License-All%20Rights%20Reserved-4b5563?style=flat-square" alt="All Rights Reserved" /></a>
  </p>
</div>

---

## Öne Çıkan Özellikler

- **Harita & Akıllı Durak Arama:** Haritada istediğiniz noktaya dokunun veya `MKLocalSearchCompleter` ile durak, istasyon ve adres arayın.
- **Ayarlanabilir Alarm Çemberi:** 100 m – 5 km arasında yarıçap seçin; hedefe kalan mesafeyi ve yaklaşımı canlı olarak izleyin.
- **Çift Çember Ön Uyarı:** Ana durak çemberinin dışında ikincil bir ön uyarı çemberi (`CLCircularRegion` + `UNLocationNotificationTrigger`) kurarak inmeden önce hazırlanın.
- **Favori Duraklar:** Ev, iş, okul veya sık kullandığınız durakları kaydedin; arama ekranının en üstünden tek dokunuşla seçin veya arama sonuçlarından yıldızla favoriye ekleyin.
- **6 Farklı Alarm Sesi & AlarmKit:** Gerçek zamanlı sentezlenen 6 farklı alarm tonu (arka plan kuyruğunda üretilen `.wav`) ve iOS 26+ cihazlarda yerel **iPhone Sistem Alarmı (`AlarmKit`)** desteği.
- **Kişiselleştirilebilir Tema:** Sistem görünümünü takip eden veya manuel seçilebilen Açık / Koyu tema.
- **%100 Cihaz İçi Gizlilik:** Hesap gerektirmez, reklamsızdır, üçüncü taraf SDK veya sunucu bağlantısı içermez.

---

## Teknoloji Yığını & Mimari

- **Arayüz:** SwiftUI, `@Observable` (Observation framework), MapKit (`Map`), UIKit (`UITextField` destekli akıcı arama alanı)
- **Konum & Bildirim:** `CoreLocation` (arka plan konum takibi ve çift geofence), `UserNotifications`
- **Ses & Sistem Alarmı:** `AVFoundation` (arka plan WAV sentezi + KVO medya ses seviyesi takibi), `AlarmKit` & `ActivityKit` (iOS 26+)
- **Eşzamanlılık:** Proje genelinde `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor` ve `SWIFT_APPROACHABLE_CONCURRENCY = YES`
- **İsteğe Bağlı Gelir Altyapısı:** StoreKit 2 modülü (`SubscriptionManager.swift`) `isMonetizationEnabled = false` bayrağı arkasında hazır tutulur; uygulama şu an tüm özellikleriyle tamamen ücretsizdir.

### Proje Yapısı

```text
.
├── Info.plist                      # Arka plan location/audio ve izin açıklamaları
├── DurakAlarm.storekit             # Yerel StoreKit 2 test yapılandırması
├── vercel.json                     # Vercel statik yayın yapılandırması (outputDirectory: docs)
├── docs/                           # Vercel & GitHub Pages web sitesi (tanıtım, gizlilik, destek, koşullar)
│   ├── index.html
│   ├── privacy.html
│   ├── support.html
│   ├── terms.html
│   ├── 404.html
│   ├── styles.css
│   ├── app.js
│   └── assets/
└── DurakAlarm/
    ├── DurakAlarmApp.swift         # Uygulama giriş noktası
    ├── ContentView.swift           # Ana harita görünümü ve durum yönetimi
    ├── PrivacyInfo.xcprivacy       # Apple gizlilik manifesti (UserDefaults CA92.1)
    ├── Models/
    │   ├── AlarmModels.swift       # AlarmTarget, PersistedArmedAlarm, AlarmRadius
    │   ├── AppSettings.swift       # Tema, ses ve ön uyarı tercihleri
    │   └── FavoriteStop.swift      # Favori durak modeli ve yerel saklama
    ├── Services/
    │   ├── AlarmAudioManager.swift     # WAV sentezi, döngüsel alarm ve ses seviyesi KVO
    │   ├── LocationAlarmManager.swift  # Geofence, kalıcı alarm durumu ve tetikleme
    │   ├── PlaceSearchManager.swift    # Debounced MapKit durak/adres arama
    │   ├── SubscriptionManager.swift   # StoreKit 2 altyapısı (ücretsiz mod bayrağı ile)
    │   └── SystemAlarmService.swift    # iOS 26+ AlarmKit entegrasyonu
    └── Views/
        ├── AlarmRingingView.swift      # Tam ekran uyandırma arayüzü
        ├── BottomControlPanel.swift    # Yarıçap ve aktif alarm kontrol paneli
        ├── OnboardingView.swift        # 3 adımlı ilk açılış deneyimi
        ├── PaywallView.swift           # Yasal bilgilendirme & opsiyonel Paywall görünümü
        ├── SaveFavoriteSheet.swift     # Favori durak kaydetme formu
        ├── SearchBarView.swift         # Favori öncelikli arama sayfası
        └── SettingsView.swift          # Tema, ses önizleme ve ön uyarı ayarları
```

---

## Kurulum ve Geliştirme

1. Depoyu klonlayın ve `DurakAlarm.xcodeproj` dosyasını **Xcode** (iOS 17.0+ SDK) ile açın.
2. **Signing & Capabilities** sekmesinden kendi **Team** hesabınızı seçin.
3. iPhone veya iOS Simülatör hedefinde **Run (`⌘R`)** ile çalıştırın.
4. Simülatörde yolculuk simülasyonu yapmak için **Features → Location** (veya Xcode alt çubuğundaki *Simulate Location*) menüsünü kullanabilirsiniz.

---

## Gizlilik ve Güvenlik

- **Sıfır Veri Toplama:** Konum verileri ve favori duraklar yalnızca cihaz içinde işlenir/saklanır; [PrivacyInfo.xcprivacy](DurakAlarm/PrivacyInfo.xcprivacy) dosyasında yalnızca `UserDefaults` (`CA92.1`) beyan edilmiştir.
- **Statik Güvenlik Taraması:** `vbsec 0.8.0` güvenlik denetiminden **PASS** (`0 CRITICAL`, `0 HIGH`, `0 MEDIUM`, `0 LOW`) sonucuyla geçmiştir.

---

## Web Sitesi (`docs/` & Vercel)

`docs/` klasörü; etkileşimli tanıtım sayfasını (`index.html`) ve App Store Connect için gereken **Gizlilik Politikası** (`privacy.html`), **Destek** (`support.html`) ve **Kullanım Koşulları** (`terms.html`) sayfalarını içerir. Kök dizindeki [vercel.json](./vercel.json) ile ek derleme adımı olmadan doğrudan **Vercel** üzerinde yayınlanmaya hazırdır.

---

## Lisans ve İletişim

- **Lisans:** [Tüm Hakları Saklıdır (All Rights Reserved)](./LICENSE)
- **Geliştirici:** Ahmet Efe Sezgin — [sezgin45efe@gmail.com](mailto:sezgin45efe@gmail.com)
