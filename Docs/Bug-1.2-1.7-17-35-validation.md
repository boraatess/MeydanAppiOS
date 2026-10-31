# Onboarding, arama, bildirim ve davet düzeltmeleri

## Yapılan değişiklikler

- Task 1: Atla butonunun tüm genişliği ve en az 48 pt yüksekliği dokunulabilir.
- Task 2: Devam butonu güvenli alt alanda sabit; üç ve üzeri seçimde üst sınır yok. Yinelenen gönderimler engellenir, kayıt hataları ekranda görünür. Hobileri kaydetme isteğinin boş başarılı yanıtı desteklenir. Tüm seçimler ile sunucu üzerinde yeniden üretim henüz yapılmadı.
- Task 4: Doğrulama ekranı açılırken otomatik resend isteği kaldırıldı. Kayıt isteği ve yeniden gönderme için eşzamanlı istek koruması var. İlk maili kayıt işleminin gönderdiği varsayımı canlı sunucu ile doğrulanmalı; kullanıcı süre sonunda yeniden gönderebilir.
- Task 12: Arama sonucundaki canlı oda başlığı katılma akışını, avatar profil akışını açar. Planlı oda başlığı yayıncı profilini açar. Callback'ler zorunlu; sessizce hiçbir şey yapmayan varsayılanlar kaldırıldı. Paylaşılan arama tasarımına göre kapak görselli oda kartları, çalışan üç nokta menüsü, tarih alanı, canlı kişi satırları ve geri düğmeli Arama başlığı eklendi. Davet penceresi için ayrıca tasarım referansı sağlanmadı.
- Task 13: APNs token'ı gelmeden FCM token istenmez; APNs kaydı sonrasında FCM token sunucuya iletilir. Uygulama tekrar aktif olduğunda izin ve kayıt yenilenir. Sunucunun tüm bildirim türlerini APNs/FCM üzerinden göndermesi ve gerçek cihazda teslimi ayrıca doğrulanmalı.
- Task 14: Kullanıcının bildirim açma işleminde sistem izni reddedilmişse Ayarlar açılır. İzin yokken yeni oda aboneliği isteği yapılmaz.
- Task 23: Davet penceresinin 220 pt sınırı genişletildi, üst boşluk azaltıldı; içerik kaydırılabilir. Başarılı davet mesajı tik ile görünür ve sorgunun otomatik temizlenmesi yüzünden kaybolmaz.
- Task 24: Seçili kategori marka rengi dolgu/çerçeve ve erişilebilirlik seçim bilgisi taşır.

## Cihaz kabul kontrolleri

1. Onboarding ikinci sayfada Atla yazısının çevresine ve satırın kenarına dokunun; giriş ekranı tek dokunuşla açılmalı.
2. İlgi alanlarında 2, 3 ve tüm seçenekleri deneyin. 2 seçimde Devam kapalı, 3 ve tüm seçimlerde açık olmalı. Başarıda ana sayfa; ağ hatasında görünür hata ve tekrar deneme olmalı.
3. Yeni hesap oluşturun; bir kayıt isteği ve ekran açılışında sıfır resend isteği olmalı. Gelen kutusunda tek doğrulama mailini, süre sonunda manuel tekrar göndermeyi kontrol edin. Doğrulanmamış hesapla yeniden giriş akışını da deneyin.
4. Ana sayfa ve Keşfet aramasında canlı oda başlığı/katılma butonu, avatar ve planlı oda başlığını deneyin.
5. Fiziksel cihazda izin açıkken uygulamayı arka plana alın. Sunucudan desteklenen her bildirim türünü gönderip banner, ses ve badge teslimini doğrulayın. Bu kontrol yalnızca uygulama içi bildirim listesinin dolmasıyla tamamlanmış sayılmaz.
6. Sistem Ayarları'nda bildirimleri kapatın; uygulamada bildirim açmayı deneyin. Ayarlar'a yönlenmeli. İzni açıp geri dönün ve oda bildirimini yeniden açın; sunucu hata kodu görünmemeli.
7. Küçük ekran ve klavye açıkken davet penceresinde arama, öneriler ve Paylaş alanına erişilebilmeli. Davet gönderildikten sonra tikli başarı mesajı kalmalı; hata durumunda başarı gösterilmemeli.
8. Kategori değiştirin ve seçili kategoriyi tekrar kapatın; yalnızca aktif kategori belirgin çerçeve taşımalı.

## Otomatik doğrulama

- `Tests/APIRequestContractTests.py`: 27 istek gövdesi geçti.
- `Tests/APIRoutingTests.py`: 60 rota ve base URL kontrolü geçti (8 servis metodu testin mevcut kapsamı dışında).
- `Tests/HobbiesResponseTests.swift`: geçti.
- iOS Simulator Debug derlemesi: başarılı. Gerçek cihaz kabul kontrolleri henüz yapılmadı.
