/// Hafs verse-by-verse recordings from the EveryAyah directory.
/// The source stores each ayah as SSSAAA.mp3 (sura/aya, three digits each).
class AyahReciter {
  const AyahReciter(this.id, this.name, this.folder, {this.style = 'مرتل'});

  final String id, name, folder, style;

  static const defaultId = 'husary';
  static const all = <AyahReciter>[
    AyahReciter('husary', 'محمود خليل الحصري', 'Husary_128kbps'),
    AyahReciter('husaryTeaching', 'محمود خليل الحصري', 'Husary_Muallim_128kbps', style: 'المصحف المعلم'),
    AyahReciter('minshawyTeaching', 'محمد صديق المنشاوي', 'Minshawy_Teacher_128kbps', style: 'المصحف المعلم مع ترديد الأطفال'),
    AyahReciter('minshawy', 'محمد صديق المنشاوي', 'Minshawy_Murattal_128kbps'),
    AyahReciter('abdulbasit', 'عبد الباسط عبد الصمد', 'Abdul_Basit_Murattal_192kbps'),
    AyahReciter('banna', 'محمود علي البنا', 'mahmoud_ali_al_banna_32kbps'),
    AyahReciter('alafasy', 'مشاري راشد العفاسي', 'Alafasy_128kbps'),
    AyahReciter('maher', 'ماهر المعيقلي', 'MaherAlMuaiqly128kbps'),
    AyahReciter('sudais', 'عبد الرحمن السديس', 'Abdurrahmaan_As-Sudais_192kbps'),
    AyahReciter('yasser', 'ياسر الدوسري', 'Yasser_Ad-Dussary_128kbps'),
  ];

  static AyahReciter byId(String? id) =>
      all.firstWhere((reciter) => reciter.id == id, orElse: () => all.first);

  String get label => '$name · $style';

  Uri urlFor(int surah, int ayah) {
    if (surah < 1 || surah > 114 || ayah < 1 || ayah > 286) {
      throw ArgumentError('Invalid surah/ayah: $surah/$ayah');
    }
    return Uri.https('everyayah.com',
        '/data/$folder/${surah.toString().padLeft(3, '0')}${ayah.toString().padLeft(3, '0')}.mp3');
  }
}
