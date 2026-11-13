# Testler

## Sohbet mesajı karakter sınırı

```sh
swiftc -module-cache-path /tmp/meydan-swift-cache \
  Meydan-IOS/Core/Validation/ChatMessageValidation.swift Tests/ChatMessageValidationTests.swift \
  -o /tmp/meydan-chat-validation-tests
/tmp/meydan-chat-validation-tests
```

499/500/501 karakter, uzun metin yapıştırma, kısaltarak düzeltme, Türkçe harfler,
birleşik emoji ve kenar boşlukları test edilir. Cihazda 500 karakteri aşan taslağın
kesilmeden korunduğunu, uyarı gösterildiğini ve gönderimin kısaltılana kadar kapalı
kaldığını kontrol edin.

## Ortak görsel yükleyici

Çalışan bir iOS simülatörü ile (Apple Silicon):

```sh
xcrun swiftc -swift-version 6 -module-cache-path /tmp/meydan-image-module-cache \
  -sdk "$(xcrun --sdk iphonesimulator --show-sdk-path)" -target arm64-apple-ios18.0-simulator \
  Meydan-IOS/Core/Components/ReliableAsyncImage.swift Tests/RemoteImageLoaderTests.swift \
  -o /tmp/meydan-image-tests
xcrun simctl spawn booted /tmp/meydan-image-tests
```

Gerçek ağ kullanmadan URLProtocol üzerinden başarılı görsel önbelleği, aynı URL'ye
eşzamanlı isteklerin paylaşımı, 503 sonrası yeniden deneme, 404 ve bozuk görsel
yanıtlarının önbelleğe alınmaması kontrol edilir. Cihazda bağlantıyı kesip geri
getirerek ve sayfayı yenileyerek başarısız görsellerin yeniden yüklendiğini kontrol edin.
403/404 döndüren veya süresi dolmuş imzalı URL'lerin sunucuda düzeltilmesi gerekir.

## İçerik filtresi testleri

Proje kökünden çalıştırın:

```sh
swiftc -swift-version 6 -module-cache-path /tmp/meydan-swift-cache \
  Meydan-IOS/Core/Validation/BlockedTerms.swift \
  Meydan-IOS/Core/Validation/ContentFilter.swift \
  Tests/ContentFilterTests.swift -o /tmp/meydan-content-filter-tests
/tmp/meydan-content-filter-tests
```

Testler `kelime filtresi son hali_5 kasım 2026.docx.pdf` dosyasından alınan 1.308
girdinin tamamını, Türkçe büyük/küçük harfleri,
noktalama işaretlerini, çok satırlı ifadeleri, görünmez karakterleri ve normal
kelimelerin içindeki kısa eşleşmelerin engellenmemesini kontrol eder.

Filtre gönderme/kaydetme sırasında çalışır. Liste girdileri tam kelime/ifade
olarak değerlendirilir; kök, ek veya bağlam analizi yapılmaz. Türkçe harfler
korunur: “şık” ile “sik” aynı sayılmaz. Belgedeki noktalama işaretleri joker
karakter değildir. Şifre, e-posta, doğrulama kodu ve arama alanları içerik
filtresine dahil değildir. Bu kontroller iOS istemcisinde uygulanır.

## Oda görseli kırpma testleri

```sh
swiftc -module-cache-path /tmp/meydan-swift-cache \
  Meydan-IOS/Features/Rooms/CreateRoom/RoomImageCropGeometry.swift \
  Tests/RoomImageCropGeometryTests.swift -o /tmp/meydan-crop-tests
/tmp/meydan-crop-tests
```

Farklı fotoğraf ve ekran boyutlarında 3:2 / 9:16 oranlarını, yakınlaştırmayı,
sürükleme sınırlarını ve dışa aktarılan alanın fotoğraf içinde kalmasını kontrol eder.

Cihazda: galeriden yatay ve dikey fotoğraf seçin; sürükleyip yakınlaştırın,
İleri ile dikey kırpmaya geçin, geri dönüp yatay konumun korunduğunu kontrol edin.
Kırp ile iki önizlemeyi doğrulayın. İlk adımda geri dönmek mevcut seçimi korumalı;
görseli kaldırmak iki kırpmayı da temizlemeli. `coverImage` dikey,
`croppedCoverImage` yatay kırpmayı taşır; iki yüklemenin de tamamlandığını doğrulayın.

## Bağlantı durumu testleri

```sh
swiftc -module-cache-path /tmp/meydan-swift-cache \
  Meydan-IOS/Core/Network/ConnectivityState.swift \
  Tests/ConnectivityStateTests.swift -o /tmp/meydan-connectivity-tests
/tmp/meydan-connectivity-tests
```

Çevrimdışı durum, bağlantının geri gelmesi, tek zaman aşımının uyarı üretmemesi,
arka arkaya başarısız kontroller ve ağ değişiminde hata sayacının sıfırlanması test edilir.
Cihazda uçak modunu açıp kapatarak giriş, sohbet, sheet ve tam ekran kırpma ekranlarında
bandı kontrol edin. Bant dokunuşları engellememeli ve bağlantı doğrulandığında kaybolmalıdır.
Wi-Fi bağlıyken internet erişimini keserek erişim kontrolünü de doğrulayın.
Uygulama aktifken API adresine önbelleksiz HEAD isteği yapılır; HTTP hata kodu almak
internetin kesildiği anlamına gelmez. Başarılı bağlantıda 30 saniye, başarısız kontrolde
5 saniye aralık kullanılır. Arka planda HTTP kontrolleri durur.

## Keşfet kapak kaynağı testleri

```sh
swiftc -module-cache-path /tmp/meydan-swift-cache \
  Meydan-IOS/Features/Discover/DiscoverCoverSource.swift \
  Tests/DiscoverCoverSourceTests.swift -o /tmp/meydan-discover-cover-tests
/tmp/meydan-discover-cover-tests
```

Boş/boşluk içeren kaynak, bulunmayan asset, mevcut asset, göreli yol, eksik host,
desteklenmeyen URL şeması, imzalı URL ve büyük harfli HTTP şeması kontrol edilir.
Bu testler uzaktaki görsel dosyalarının erişilebilirliğini doğrulamaz. Cihazda gerçek
Keşfet verisiyle başarılı yükleme, 404/403 yanıtı, bağlantı kesilmesi ve kartlar arası
geçiş kontrol edilmelidir.

## Engellenen kullanıcı filtreleme testleri

```sh
swiftc -module-cache-path /tmp/meydan-swift-cache \
  Meydan-IOS/Core/Managers/BlockedUsersFilter.swift \
  Tests/BlockedUsersFilterTests.swift -o /tmp/meydan-blocked-users-tests
/tmp/meydan-blocked-users-tests
```

Kullanıcı ID'si, ID olmayan mesajlarda kullanıcı adı eşleştirmesi, engelleme/kaldırma,
eski sunucu yanıtlarının yeni işlemi geri almaması ve oturum sıfırlama test edilir.
Cihazda: açık sohbetten engelleyin; eski/yeni mesajların, katılımcının ve önerilerin
kaybolduğunu doğrulayın. Ana sayfa, Keşfet, arama, favoriler, takip listeleri ve
bildirim listesini kontrol edin. Ayarlardan engeli kaldırıp içeriklerin tekrar
listelenmesini ve farklı hesapta önceki hesabın engellerinin taşınmadığını doğrulayın.
İlk engel listesi isteği başarısızsa içerik gösterilmez ve genel yeniden deneme uyarısı
çıkar. Engellenenler ayar ekranı yönetim için filtrelenmez.

## API v1 rota kontrolü

```sh
python3 Tests/APIRoutingTests.py
```

Postman rota kopyasıyla base URL, endpoint ve HTTP metotlarını karşılaştırır. Gövde ve
response uyumluluğu canlı ortamda ayrıca doğrulanmalıdır; kalan sözleşme farkları `Docs/API-v1-migration.md`
dosyasındadır. Test ağ isteği göndermez.

## Auth sözleşmesi ve log testi

```sh
swiftc -module-cache-path /tmp/meydan-swift-cache \
  Meydan-IOS/Models/AuthModel.swift \
  Meydan-IOS/Core/Network/AuthDebugLog.swift \
  Tests/AuthContractTests.swift -o /tmp/meydan-auth-tests
/tmp/meydan-auth-tests
```

Login/sosyal giriş JSON alanlarını, kök/data içindeki oturum token çözümlemesini ve
logların hassas alanları maskelemesini kontrol eder. Gerçek Google/Apple girişini doğrulamaz.

## Postman request gövdeleri

```sh
python3 Tests/APIRequestContractTests.py
```

Gerçek request struct'larını derleyip JSON anahtarlarını ve değer tiplerini kişisel örnek
veri içermeyen Postman sözleşmesiyle karşılaştırır. Mail OTP'nin sayı, reset OTP'nin string
olması; çift kapak, ticket ve anket alanları kontrol edilir. API'ye istek göndermez.

## API response sarmalları

Bildirim butonlarının canlı/planlı/sona ermiş oda durumları ve durum geçişleri:

```sh
swiftc -module-cache-path /tmp/meydan-swift-cache \
  Meydan-IOS/Models/MeModel.swift Meydan-IOS/Models/RoomModel.swift \
  Meydan-IOS/Models/RoomServiceModels.swift Meydan-IOS/Models/NotificationModel.swift \
  Tests/NotificationRoomStatusTests.swift -o /tmp/meydan-notification-status-tests
/tmp/meydan-notification-status-tests
```

```sh
swiftc -module-cache-path /tmp/meydan-swift-cache \
  Meydan-IOS/Models/MeModel.swift Meydan-IOS/Models/RoomModel.swift \
  Meydan-IOS/Models/RoomServiceModels.swift Meydan-IOS/Models/NotificationModel.swift \
  Meydan-IOS/Models/OtherUser.swift \
  Meydan-IOS/Models/BlockedUser.swift Tests/APIResponseEnvelopeTests.swift \
  -o /tmp/meydan-envelope-tests
/tmp/meydan-envelope-tests
```

## Oturum yenileme

```sh
swiftc -module-cache-path /tmp/meydan-swift-cache \
  Meydan-IOS/Models/AuthModel.swift Meydan-IOS/Core/Network/AuthSessionPolicy.swift \
  Tests/AuthSessionPolicyTests.swift -o /tmp/meydan-session-tests
/tmp/meydan-session-tests
python3 Tests/SessionRefreshTests.py
```

Korumalı/açık endpoint ayrımı, token süresi, tek yenileme görevi paylaşımı, rotasyon,
logout yarışı, ağ hatasında oturumun korunması ve reddedilen refresh'in temizlenmesi.
Testler gerçek token, ağ veya Keychain kullanmaz.

## Hobiler response testi

```sh
swiftc -module-cache-path /tmp/meydan-swift-cache \
  Meydan-IOS/Models/InterestModel.swift Tests/HobbiesResponseTests.swift \
  -o /tmp/meydan-hobbies-tests
/tmp/meydan-hobbies-tests
```

## Profil yayın sıralaması

```sh
swiftc -module-cache-path /tmp/meydan-swift-cache \
  Meydan-IOS/Models/UserProfileModel.swift Tests/ProfileBroadcastOrderTests.swift \
  -o /tmp/meydan-profile-order-tests
/tmp/meydan-profile-order-tests
```

Canlı yayınların planlanan yayınlardan önce gelmesi, planlı yayının canlıya geçişi,
tarih sıralaması, eşit tarihlerde kararlı sıralama ve boş liste kontrol edilir.
Cihazda profil üst bilgisinin sabit kaldığını, geçmiş yayınların görünmediğini,
yayın başlatıldıktan ve sohbetten dönüldükten sonra listenin yenilendiğini kontrol edin.

## RTDB anket sonuçları

```sh
swiftc -module-cache-path /tmp/meydan-swift-cache \
  Meydan-IOS/Models/RealtimePoll.swift Tests/RealtimePollTests.swift \
  -o /tmp/meydan-rtdb-poll-tests
/tmp/meydan-rtdb-poll-tests
```

Sıfır oy, sunucudaki gerçek oy dağılımı, bitiş zamanı, sayısal anahtarlı RTDB seçenek
nesneleri, seçenek ID sırası, çoklu seçim ve bozuk verinin reddi kontrol edilir.
İki cihazda anket açma/oylama/sonlandırma ve odaya tekrar girme akışını doğrulayın.
