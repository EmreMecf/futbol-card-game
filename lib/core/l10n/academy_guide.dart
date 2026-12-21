import '../router/app_routes.dart';

/// Two actions per sandbox module. Actual assets/coins/invites are untouched.
class AcademyGuide {
  final String title;
  final String intro;
  final List<String> actions;
  final String success;
  final String route;
  const AcademyGuide(this.title, this.intro, this.actions, this.success, this.route);
  static const modules = [
    AcademyGuide('KOLEKSİYON EĞİTİMİ', 'Koleksiyondaki kartları mevki ve nadirliğe göre süzebilirsin. Önce forvet filtresini, sonra uygun kartı seç.', ['FORVET FİLTRESİ', 'KARTI İNCELE'], 'Kartın mevki, güç ve nadirlik bilgilerini gördün. Kart sahipliği değişmedi.', AppRoutes.collection),
    AcademyGuide('KADRO EĞİTİMİ', '11 kişilik kadronun eksik mevkii forvet. Aynı futbolcuyu iki kez kullanamazsın. Forveti seçip örnek kadroyu kaydet.', ['FORVETİ EKLE', 'KADROYU KAYDET'], 'Örnek 4-4-2 kadro tamamlandı. Gerçek kadron değişmedi.', AppRoutes.deck),
    AcademyGuide('SANDIK EĞİTİMİ', 'Sandık hakkı maçtaki taktik enerjisinden ayrıdır. Sandığı seçerek kilidini aç; normal oyunda süre dolunca açabilirsin. Eğitimde bekleme kısaltılmıştır.', ['KİLİDİ AÇ', 'ÖRNEK SANDIĞI AÇ'], 'Sandık açılışını tamamladın. Gerçek ödül verilmedi; gerçek sandıklar Sandıklar ekranındadır.', AppRoutes.chests),
    AcademyGuide('KART GELİŞİMİ EĞİTİMİ', 'Gelişim kopyaları ve altın ile kart seviyesini yükseltebilirsin. Gerçek maliyet ve güç etkisi Gelişim ekranındaki etkin kurallara bağlıdır.', ['KOPYALARI KONTROL ET', 'ÖRNEK SEVİYE ATLA'], 'Örnek kartın bir seviye yükseldi. Gerçek altın veya kopya harcanmadı.', AppRoutes.progress),
    AcademyGuide('GÖREV VE SEZON EĞİTİMİ', 'Görev şartlarını kontrol et, tamamlandığında ödülü al. Sezon ilerlemesi ile açık kademelerdeki ödülleri toplayabilirsin.', ['GÖREVİ KONTROL ET', 'ÖRNEK ÖDÜLÜ AL'], 'Görev ve sezon ödülü akışını öğrendin. Gerçek ödül verilmedi.', AppRoutes.season),
    AcademyGuide('KOZMETİK VE MAĞAZA EĞİTİMİ', 'Mağaza ve envanterdeki kozmetikler görünümü değiştirir. Bu örnekte sahip olduğun çerçeveyi seçip kullan; satın alma yapmayacaksın.', ['ÇERÇEVEYİ SEÇ', 'ÖRNEK ÇERÇEVEYİ KUŞAN'], 'Örnek görünüm değişti. Para harcanmadı. Gerçek ürünün fiyatını ve içeriğini satın almadan önce kontrol et.', AppRoutes.inventory),
    AcademyGuide('LİG VE ARKADAŞ EĞİTİMİ', 'Dereceli maçlar lig ilerlemesini etkiler. Arkadaş maçı ödül ve lig puanı vermez. Risksiz özel maç seçeneğini kullanmayı öğren.', ['ÖZEL MAÇI SEÇ', 'ÖRNEK DAVETİ HAZIRLA'], 'Arkadaş maçı akışını öğrendin. Gerçek davet gönderilmedi.', AppRoutes.friends),
    AcademyGuide('EMOJİ VE REKLAM EĞİTİMİ', 'Maç içi emoji iletişim içindir ve kart gücünü değiştirmez. Ödüllü reklam isteğe bağlıdır; maç aralarında kısa bir reklam çıkabilir. Bu eğitimde reklam açılmaz.', ['ÖRNEK EMOJİYİ GÖNDER', 'REKLAMSIZ DEVAM ET'], 'Arena rehberi tamamlandı. Ödüllü reklam izlemek veya satın almak zorunlu değildir.', AppRoutes.emotes),
  ];
}
