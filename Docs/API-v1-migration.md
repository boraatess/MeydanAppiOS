# Postman v1 istek denetimi — 8 Ekim 2026

Kaynak: https://documenter.getpostman.com/view/37278401/2sBYHNYP6G

Base URL: `https://api-zdd5qvo6wa-uc.a.run.app/api/v1`

Güncel koleksiyondaki 55 örnek; yöntem, yol, query, JSON alanları/değer tipleri ve
multipart alanları açısından kontrol edildi. Değer içermeyen sözleşme kopyası:
`Tests/Fixtures/postman-v1-requests.json`. Örnekler tam bir API şeması değildir;
örnekte olmayan mevcut profil alanları zorunlu olarak kaldırılmadı.

## Düzeltilen istekler ve çağıran akışlar

- Auth yolları `/auth/*`; login ve sosyal girişte mevcut FCM token `fcm_token`.
- Sosyal girişte `id_token`, Apple için varsa `fullName`. Google girişinde önceki Firebase tabanlı akış korunuyor; yeni alınan Firebase ID token
  gönderiliyor. Backend'in token doğrulama ayarları gerçek Google/Apple oturumuyla test edilmeli.
- Mail OTP: `email` ve sayısal `code`; eski `userId` koşulu kaldırıldı.
  Parola sıfırlama kod kontrolü: `email` ve string `code` (baştaki sıfırlar korunur).
- Profil doğum tarihi: üst seviyede `birthday`; ilgi alanları: `hobby_ids`.
- Parola kontrolünün döndürdüğü `ticket`, parola değiştirme/silme/dondurma isteğine taşınır.
- Google/Apple hesaplarında silme ve dondurma akışları parola kontrolü yapmaz;
  mevcut Bearer oturumu ile `ticket` alanı olmadan istek gönderir. API'nin sosyal
  hesaplar için bu gövdeyi kabul etmesi canlı ortamda doğrulanmalıdır.
  Parola değiştirmede `new_password`, `confirm_password` kullanılır. Ticket olmadan işlem yapılmaz.
  Ticket yanıtı için kök veya `data.ticket` desteklenir; eski `accessPermitToken` desteği korunur.
- Oda oluşturma/düzenleme: `coverImage` ve `croppedCoverImage`.
  Galeri kırpmasındaki dikey/yatay görseller ayrı yüklenir. Stok görsel tek dosya olduğunda
  iki alan aynı URL'yi kullanır. Düzenlemede görsel değiştirilmezse mevcut dikey kapak korunur.
  Keşfet dikey alanı; ana sayfa/profil kırpılmış alanı kullanır, eski `image` fallback'i korunur.
- Upload: multipart `file` + metin `type`; multipart Content-Type sınırını Alamofire oluşturur.
  Profil ve oda aynı upload uygulamasını kullanır. Belgede yalnız `avatar` örneği var;
  mevcut `room/report/others` türlerinin sunucu tarafından kabulü canlı ortamda doğrulanmalı.
- Odaya katılma/ayrılma: yalnız `roomId` (fazladan `id` kaldırıldı).
- Davet: kullanıcı adı profil servisinde ID'ye çözülüp `targetUserId` gönderilir.
- Anket oluşturma: `thisMultiple: false`; oy: sayısal `optionIds` dizisi.
  Sonlandırma: `POST /rooms/:id/polls/end`; başarı gelmeden yerel anket kapanmaz.
- Bildirimleri topluca okuma: `fcmToken`; oda hatırlatıcı toggle isteği gövdesiz.
- Takip listesi: `/social/network/:id?type=followers|following&page=...&limit=20`;
  iki liste ayrı sayfalanıp mevcut ekran modeline birleştirilir.
- Engellenen kullanıcılar tüm sayfalardan yüklenir. Tekrarlanan sayfada eksik listeyi
  başarılı saymak yerine hata döndürülür. Ağ/listenin JSON biçimi tanınmazsa boş liste varsayılmaz.
- Bildirim ve kullanıcı odaları isteklerine açık `page=1&limit=20` eklendi.
  Bu ekranların devam sayfalarını yüklemesi ayrı UI işidir; tüm sonuçları getirdiği iddia edilmez.

## Karşılaştırılıp korunan alanlar

Kayıt, OTP yeniden gönderme, forgot/reset-password, profilin mevcut güncelleme alanları,
parola kontrolü, destek, şikayet, FCM aboneliği, ban, mention ve favori toggle
alanları kontrol edildi. Favori toggle `streamerId` gönderir.
GET isteklerine örnek koleksiyonda kalmış anket/favori body'leri eklenmedi.
Arama mevcut birleşik `/search?q=...&type=all&page=1&limit=20` yolunu kullanır.

## Kullanılmayan veya belgesi eksik işlemler

- `POST /auth/refresh-token`: örnek `refreshToken` alanını içeriyor; mevcut uygulamada
  refresh token saklama/yenileme akışı yok. Otomatik yeniden deneme eklenmedi.
- `GET /social/search`: kişi araması için alternatif; uygulama birleşik aramayı kullanıyor.
- `GET /rooms/:id/poll`: kullanılmıyor; anket detayları ve sonuçları doğrulanan RTDB
  `rooms/{roomId}/polls/current` sözleşmesinden gerçek zamanlı okunuyor.
- Koleksiyonda karşılığı olmayan yollar korundu: email değiştirme/doğrulama, kullanıcı/oda
  paylaşım linkleri, oda erişim kontrolü/katılımcılar, gecikmeli kapatma, tek bildirim okuma.
  Bunların yeni sunucuda çalıştığı doğrulanmadı. Özellikle tek bildirim okuma tümünü okuma
  işlemine, gecikmeli kapatma anında bitirmeye eşlenmedi.

## Doğrulama ve sınırlar

- `python3 Tests/APIRequestContractTests.py`: 27 JSON isteği örnek alan/tipleriyle karşılaştırılır;
  doğum tarihi gövdesi ve ticket olmayan/başarısız yanıtların reddi ayrıca test edilir.
- `python3 Tests/APIRoutingTests.py`: 58 servis yolu/metodu doğrulanır; belgesiz 10 metot
  açık istisna listesindedir. Upload delegasyonu ayrıca kaynak incelemesiyle doğrulandı.
- Auth log testi request/response içindeki token/parola/kod/ticket maskelemesini kontrol eder.
- Son anket/sayfalama değişiklikleri dahil iOS Debug derlemesi başarılı (`CODE_SIGNING_ALLOWED=NO`).

Bu çalışma request sözleşmesi denetimidir. Gerçek hesaplarla yazma/silme isteği veya
uçtan uca oturum testi yapılmadı. Liste response'ları için örnek yanıtlar bulunmadığından,
mevcut response modellerinin tamamının yeni API ile uyumlu olduğu iddia edilmez.

## 9 Ekim — 401 incelemesi

Sosyal giriş artık eksik alan (400) yerine token doğrulama (401) hatası döndürüyor.
Postman örneğindeki token metni, doğrulayıcının Google mı Firebase mi olduğunu kanıtlamaz.
Önceki geçişte bu metne dayanarak yapılan token türü değişikliği geri alındı: Google SDK
credential'ı ile Firebase oturumu açılır ve zorla yenilenmiş Firebase ID token `id_token`
alanında gönderilir. Bu, geçiş öncesindeki uygulama davranışını korur; backend uyumu
henüz canlı oturumla doğrulanmadı. Debug log yalnız token kaynağını belirtir.
Normal login'in 401 yanıtı ayrı incelenmelidir: yeni veritabanında hesap/parola eşleşmesi,
hesabın sosyal giriş hesabı olup olmadığı ve sunucunun auth kayıtları kontrol edilmelidir.
İstemcide parola değiştirilmedi ve alternatif tokenlarla otomatik tekrar denenmedi.

## Geçici Debug log ayarı

Kullanıcının isteğiyle `AuthDebugLog.masksSensitiveValues` Debug derlemesinde `false`
olarak ayarlandı. Auth request/response JSON'unda parola ve tokenlar açık görünür.
Tekrar maskelemek için Debug dalındaki değeri `true` yapın. Release dalında maskeleme
korunur; AuthService body log çağrıları yalnız `#if DEBUG` içinde çalışır.

## Mail onayı Authorization düzeltmesi

`/auth/*` için topluca kaldırılan Authorization başlığı düzeltildi. `confirm-mail` ve
`resend-otp`, TokenStorage'da mevcutsa Bearer token gönderir. Login/register/social-login
ve parola sıfırlama gibi açık giriş endpoint'lerine eski oturum tokenı gönderilmez.
Register yanıtında token yoksa bu değişiklik token üretemez; sunucu yanıtı kontrol edilmelidir.

## Register yanıtı: data.tokens desteği

Gerçek 201 yanıtıyla doğrulanan `data.tokens.access_token`, `refresh_token`,
`data.user.id`, `email_verified`, `is_onboarded` alanları ortak register/login
modelinde okunur. Eski token biçimleri korunur. Register'da doğrulanmamış mail için
access token kaydedildikten sonra profil isteği beklenmeden OTP ekranına geçilir.
Login'de doğrulanmamış mail akışında da token OTP isteği için TokenStorage'a alınır.
Refresh token modelde okunur; otomatik yenileme/saklama akışı bu düzeltmeye dahil değildir.
Test fixture'ları gerçek kimlik bilgileri içermez.

## Google sağlayıcı tokenı düzeltmesi

401 dönen gerçek istekteki tokenın issuer/audience alanları Firebase Auth tokenı
olduğunu doğruladı. Postman Google ID token örneğine uygun olarak login ve kayıt
ekranları artık Google SDK `result.user.idToken.tokenString` değerini `id_token`
olarak gönderir. Firebase oturumu ayrı olarak açılır; Firebase ID token backend
isteğine aktarılmaz. FCM tokenı değişmez. Bu not önceki Firebase tokenı geri alma
kararının yerini alır. Google tokenıyla da 401 devam ederse backend'in kabul ettiği
OAuth client ID/audience ve doğrulayıcı türü kontrol edilmelidir; uyum henüz canlı
girişle doğrulanmadı.

## Profil, engellenenler ve ana sayfa gerçek yanıtları

200 yanıtlarıyla doğrulanan `data.user`, `data.blocked_users`, `data.rooms` yapıları
modellerde desteklenir; eski yanıt biçimleri korunur. Profilde `email_verified`,
üst seviye avatar/bio/hobbies, takip sayıları ve `is_onboarded` okunur. Yeni tek oda
listesi eski takip/ilgi kategorilerine tahminen bölünmeden ana sayfaya aktarılır.
Eksik blocked_users alanı boş liste olarak kabul edilmez. `/hobbies/all` isteğindeki
`token: nil` kaldırılıp mevcut TokenStorage tokenı bağlandı. Kategorilerin başarılı
response örneği henüz görülmedi; onun JSON uyumu ayrıca doğrulanmalı.

`Tests/APIResponseEnvelopeTests.swift` kişisel veri içermeyen yanıt örnekleriyle
sarmal çözümlemesini, alan eşlemelerini ve eski profil yanıtı uyumluluğunu doğrular.

## Keşfet gerçek yanıtı

`data.rooms` ve `data.pagination` artık okunur. Keşfet kartları doğrudan bu listeden
üretilir; boş yanıt önceki kartları temizler. Dikey kapak `coverImage`, yayıncı avatarı
`host.avatar` üzerinden alınır. Paylaşılan `LIVE` durumu mevcut canlı durumuna (1)
eşlenir; diğer metin durumları henüz sözleşmeyle doğrulanmadığı için planlandı (0)
varsayılmaz. Eski sayısal durum ve feed yanıtları korunur. Sayfalama modeli okunur;
Keşfet'in sonraki sayfaları yükleme davranışı bu düzeltmede değiştirilmedi.

## Bildirim listesi gerçek yanıtı

`data.notifications` ile aynı seviyedeki `total`, `unreadCount`, `page`, `limit`,
`totalPages` alanları modele eklendi (`total`, mevcut `count` özelliğine eşlenir).
Eski liste biçimleri korunur. Eksik/bozuk liste başarılı boş sonuç olarak kabul edilmez.
Boş liste ve metadata örneği test edildi; dolu bildirim öğesinin alanları için gerçek
örnek henüz gelmedi. Bu değişiklik sonraki sayfa yükleme veya badge UI eklemez.

## Access token yenileme ve oturum sonlandırma

Önceki “refresh akışı yok” notunun yerini alır. Login/register/social-login yanıtındaki
access ve refresh tokenlar Keychain'de saklanır. Tüm Alamofire servisleri ortak
`APIClient.session` kullanır. Korumalı istekte access token süresi bitmişse (30 saniye
payla) önce `POST /auth/refresh-token` çağrılır; gövde `{"refreshToken":"..."}`.
Yeni tokenlar `data.tokens.access_token/refresh_token` biçimiyle okunur. Refresh yanıtı
henüz gerçek ortamda paylaşılmadığından bu yanıt biçimi canlı ortamda doğrulanmalıdır.

Eşzamanlı istekler aynı yenileme görevini paylaşır. 401 alan bir istek en fazla bir kez
tekrarlanır. Login/register/social-login/parola sıfırlama 401'leri yenileme tetiklemez.
Token yoksa, refresh token yoksa veya refresh 401/403 dönerse oturum temizlenip girişe
yönlendirilir. Ağ hatası, sunucu hatası veya bozuk refresh yanıtı oturumu silmez.
Çıkış/hesap değişiminden sonra gelen refresh yanıtı uygulanmaz; yenileme sırasında
engellenen kullanıcı listesi aynı oturum olarak korunur.

Eski sürümden kalan oturumlarda refresh token saklanmamıştır; bir kez tekrar giriş gerekir.
Testler: `Tests/AuthSessionPolicyTests.swift` ve `python3 Tests/SessionRefreshTests.py`.
İkincisi üretim coordinator kodunu sahte HTTP ve bellek içi token deposuyla çalıştırır;
20 eşzamanlı yenileme, token rotasyonu, logout yarışı, ağ kesintisi ve 401 reddini doğrular.
Gerçek hesaplarla canlı token yenileme veya uçtan uca UI testi yapılmadı.

## Hobiler gerçek 200 yanıtı

`HobbiesResponse` artık `data.hobbies` listesini okur; eski kök `hobbies` desteği
korunur. `Hobby.order` isteğe bağlı olarak okunur ve sunucunun liste sırası korunur.
Eksik liste boş sonuç olarak kabul edilmez. `Tests/HobbiesResponseTests.swift` yeni,
eski, boş ve eksik liste durumlarını doğrular. Bu model tüm kategori ekranlarında ortaktır.

## Başkasının profilinin gerçek yanıtı

`OtherUserResponse`, `data.user` içindeki kullanıcıyı ve `is_following`,
`is_favorited`, `is_blocked`, `is_me`, `is_follower` bayraklarını okur. Eski kök
alanlar korunur. Ekranın takip sayıları `followers_count/following_count` kullanır.
Ortak profil hobileri hem ID string dizisini hem `_id/name` nesnelerini destekler;
mevcut ilgi alanı seçimleri için ID listesine eşlenir. Yeni ve eski yanıt testleri geçti.

## Favoriler görünürlüğü

Gerçek `data.streamers`/`activeRoom` örneğiyle liste, canlı bayrağı, oda ID ve başlığı
regresyon testine eklendi. Mevcut model bu alanları destekliyordu; iç içe bozuk yanıtın
sessizce boş listeye dönüşmesi kaldırıldı. Favoriler ekranı açılışta güncel listeyi alır;
engel filtresi hazır değilse önce yükler ve yükleme/hata durumunu ayrı gösterir.
Böylece henüz filtre hazır değilken “favorin yok” gösterilmez. Engelli yayıncılar gizli kalır.
Cihazdaki tüm görünürlük koşullarının doğrulanması için tekrar deneme gerekir.

## 15 Ekim — profil kartları ve sohbet Firebase oturumu

Planlanan/geçmiş yayın kartları host.fullName, eksikse profil sahibinin adıyla beslenir;
ad yoksa kullanıcı adı gösterilir. Avatar eşlemesi host.avatar alanını da destekler.

Sohbet dinleyicilerinden ve mesaj göndermeden önce Firebase oturumu ve SDK ID token
alımı kontrol edilir. RTDB dinleyici iptali ve mesaj yazma hataları kullanıcıya gösterilir;
başarısız mesaj metni giriş alanı boşsa geri konur. Uygulama logout'u Firebase'i de kapatır.
Custom token gelmeyen normal/Apple girişinde önceki Firebase oturumu temizlenir;
Google girişinde yeni açılmış Google/Firebase oturumu açıkça korunur.

Backend access/refresh JWT'si Firebase custom token yerine kullanılamaz. Önceki gerçek
register örneğinde firebaseToken yoktu; local/Apple kullanıcılar için backend'in Firebase
custom token sağlaması veya belgelenmiş ayrı bir edinme akışı gerekir. Endpoint uydurulmadı.
Firebase UID ile backend user ID eşleşmesi ve RTDB kuralları canlı ortamda doğrulanmadı.

## 16 Ekim — RTDB katılımcı listesi

Android akışıyla uyumlu olarak `fetchRoomViewers` artık
`https://meydan-new.europe-west1.firebasedatabase.app` veritabanındaki
`rooms/{roomId}/viewers` yolunu `getData()` ile tek seferlik okur. Child key kullanıcı
ID'sidir; objeden username, fullName ve avatar çözülür. Boş snapshot boş liste döndürür;
okuma/izin hataları boş listeye çevrilmez. Katılımcı paneli her açılışta yeniden yükler,
engellenen kullanıcılar UI'da filtrelenir. Realtime listener eklenmedi.

Canlı kişi sayısı rozeti de aynı kaynağı kullanır; mevcut 60 saniyelik yenilemesi korunur.
Odaya katılma/ayrılma REST istekleri değişmedi. Firebase oturumu ve yeni veritabanının
security rules erişimi cihazda doğrulanmalıdır.

## Anket sonuçlarında sahte başlangıç oyları düzeltmesi

Anket oluşturulurken her seçeneğe `Int.random(in: 1...50)` ile örnek oy ekleniyordu.
Bu nedenle hiç oy kullanılmadan yüzdeler görünüyordu. Örnek oylar kaldırıldı; yeni
anket boş sayaçla başlar ve toplam sıfırken tüm yüzdeler sıfırdır. Oluşturma başarılı
olmadan yerel anket aktifleşmez; oy isteği başarısızsa sayaç artmaz. Aynı cihazdaki
tekrarlı gönderimler engellenir. Sonuç çubuğu genişliği ekran yerine kendi satırının
genişliğinden hesaplanır.

## RTDB anket sonuçları

Güncel kullanıcı Firebase örneğine göre aktif anket yolu:
`rooms/{roomId}/polls/current` altında `question`, `allowMultiple`, `isActive`, milisaniye
cinsinden `createdAt` / `expiresAt` ve `options: [{id, text, votes}]` var.
Kişisel oy dinleyicisi halen önceki `messages/{roomId}/poll_votes/{backendUserId}`
yolunu kullanıyor. Güncel paylaşılan örnekte kişisel oy kayıtları bulunmadığından
bu yolun yeni sunucu yapısındaki karşılığı ayrıca doğrulanmalıdır.

- Sonuçlar `.value` dinleyicisiyle `options[].votes` üzerinden hesaplanır; istemci oy
  sayacı artırmaz. Başarılı HTTP yanıtı da toplamlara ayrıca eklenmez.
- Oluşturma, oy verme ve sonlandırma mevcut HTTP API üzerinden yapılır; RTDB'ye
  doğrudan yazılmaz. Oy isteği görüntüdeki indeks yerine gerçek seçenek ID'sini taşır.
- Çoklu seçim `allowMultiple` ile yönetilir. Kullanıcının kendi oy kaydı okunmadan
  gönderim açılmaz; oy vermiş kullanıcı sonuç ekranına gider.
- Yeni anket kimliği `createdAt` ile takip edilir. Anket silinirse ekran state'i
  temizlenir; `isActive` ve `expiresAt` bitiş durumunu belirler.
- Odadan çıkışta dinleyiciler ve süre zamanlayıcısı kaldırılır. Hatalı sonuç / izin
  hatası sıfır oy gibi sunulmaz; arayüzde hata gösterilir.
- Backend yeni anket oluştururken önceki `poll_votes` kayıtlarını temizlemelidir;
  paylaşılan oy kaydı biçiminde anket kimliği bulunmuyor.

Model testleri sıfır oy, gerçek toplamlar, süre dolması, sıralanmamış seçenek ID'leri,
çoklu seçim ve bozuk verileri kapsar. İki oturumla canlı oy akışı cihazda doğrulanmalı.
