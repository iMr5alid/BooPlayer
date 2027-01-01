/** Every word on the screen. */
import { TICKS, type Item } from "./emby/types";

export const t = {
  home: "الرئيسية", search: "بحث", explore: "استكشاف", libraries: "المكتبات", settings: "الإعدادات",
  watching: "متابعة المشاهدة", added: "أُضيف حديثًا", forYou: "مختارات لك", everyDay: "يتغيّر كل يوم",
  topMovies: "أفلام هذا الأسبوع", topSeries: "مسلسلات هذا الأسبوع", platforms: "المنصات", genres: "التصنيفات", myList: "قائمتي",
  bestMovies: "أعلى الأفلام تقييمًا", bestSeries: "أعلى المسلسلات تقييمًا",
  play: "تشغيل", resume: "متابعة", details: "التفاصيل", addToList: "أضف لقائمتي", inList: "في قائمتي", removeFromList: "إزالة من قائمتي",
  watched: "شوهد", markWatched: "تحديد كمُشاهَد", markUnwatched: "تحديد كغير مُشاهَد", fromStart: "من البداية", all: "عرض الكل",
  seasons: "المواسم", episodes: "الحلقات", cast: "طاقم التمثيل", similar: "محتوى مشابه", version: "النسخة", openSeries: "فتح المسلسل",
  movie: "فيلم", series: "مسلسل", person: "شخص", next: "التالي",
  subtitles: "الترجمة", audio: "الصوت", quality: "الجودة", speed: "السرعة", chapters: "المشاهد", off: "إيقاف", original: "الأصلية", more: "المزيد", less: "إخفاء", close: "إغلاق",
  timing: "توقيت الترجمة", timingHelp: "يمين ويسار ٥٠٠ ملي ثانية، فوق وتحت ١٠٠", reset: "تصفير", look: "شكل الترجمة",
  nextEpisode: "الحلقة التالية", watchNow: "شاهد الآن", dismiss: "لا، شكرًا", skipIntro: "تخطي المقدمة", skipRecap: "تخطي الملخص", skipCredits: "تخطي الشارة",
  lowered: "خُفّضت الجودة لتناسب هذا الجهاز", cantPlay: "تعذّر تشغيل الفيديو", cantPlayHelp: "هذه الشاشة لا تدعم هذا الملف، ولم يتمكن السيرفر من تحويله.", stopped: "توقّف البث قبل النهاية", tryAgain: "إعادة المحاولة", back: "رجوع",
  nothing: "لا يوجد شيء هنا بعد", noResults: "لا توجد نتائج", searchHint: "ابحث عن فيلم أو مسلسل أو ممثل", loadFailed: "تعذّر الاتصال بالسيرفر",
  trialCode: "رمز التجربة", trialCodeHelp: "اكتب الرمز اللي وصلك", enter: "دخول",
  wrongTrialCode: "الرمز غير صحيح أو انتهى. تأكد منه وجرّب مرة ثانية.", trialNoAnswer: "المكتبة ما ترد الحين. جرّب بعد شوي.",
  trialOver: "انتهت مدة التجربة", trialThanks: "شكرًا لأنك جرّبت التطبيق.",
  signIn: "تسجيل الدخول", connect: "Emby Connect", withCode: "الدخول برمز من الجوال", withPassword: "الدخول بالبريد وكلمة المرور", byAddress: "الدخول بعنوان السيرفر",
  email: "البريد الإلكتروني أو اسم المستخدم", userName: "اسم المستخدم", password: "كلمة المرور", address: "عنوان السيرفر", codeHelp: "افتح هذا العنوان من جوالك واكتب الرمز", codeWaiting: "ننتظر تأكيد الرمز…", pickServer: "اختر السيرفر",
  wrongPassword: "البريد أو كلمة المرور غير صحيحة", noInternet: "تعذّر الوصول إلى Emby Connect. تأكد من اتصال الشاشة بالإنترنت.", unreachable: "تعذّر الوصول إلى السيرفر", noServers: "لا توجد سيرفرات مرتبطة بهذا الحساب", working: "لحظة…",
  nameQuestion: "اسمك الطيب ؟", pickAvatar: "اختر الافاتار اللي يناسبك", welcome: "ياهلا فيك", skip: "تخطي", save: "حفظ", continue: "متابعة", yourName: "اسمك",
  me: "أنت", changeMe: "تغيير الاسم والافاتار", signOut: "تسجيل الخروج", signOutAsk: "تسجيل الخروج من هذه الشاشة؟", yes: "نعم", no: "لا",
  calendar: "التقويم", recent: "شوهد مؤخرًا", today: "اليوم",
  play_: "التشغيل", autoNext: "تشغيل الحلقة التالية تلقائيًا", autoSkip: "تخطي المقدمة تلقائيًا", maxQuality: "أعلى جودة", maxQualityNote: "الأصلية تشغّل الملف كما هو بدون تحويل", audioLanguage: "لغة الصوت المفضلة", subtitleLanguage: "لغة الترجمة المفضلة", asFile: "حسب الملف",
  size: "الحجم", color: "اللون", background: "الخلفية", position: "الموضع", font: "الخط", bold: "خط عريض",
  sample: "هكذا ستظهر الترجمة على الشاشة", account: "الحساب", server: "السيرفر", tv: "هذه الشاشة", check: "ما تدعمه هذه الشاشة", supported: "مدعوم", notSupported: "غير مدعوم", appVersion: "إصدار التطبيق",
  on: "مفعّل", exit: "الخروج من التطبيق؟"
} as const;

const number = new Intl.NumberFormat("ar-SA-u-nu-latn");
export const count = (value: number) => number.format(value);

const some = (value: number, one: string, two: string, few: string, many: string) =>
  value === 1 ? one : value === 2 ? two : value % 100 >= 3 && value % 100 <= 10 ? `${value} ${few}` : `${value} ${many}`;

export const titlesIn = (value: number) => some(value, "عمل واحد", "عملان", "أعمال", "عملًا");
export const seasonsIn = (value: number) => some(value, "موسم واحد", "موسمان", "مواسم", "موسمًا");

/** A length as people say it: ١س ٢٠د. */
export function length(ticks: number | undefined): string {
  const minutes = Math.round((ticks ?? 0) / TICKS / 60);
  if (minutes < 1) return "";
  const hours = Math.floor(minutes / 60), rest = minutes % 60;
  return [hours && `${hours} س`, rest && `${rest} د`].filter(Boolean).join(" ");
}

export function clock(seconds: number): string {
  const whole = Math.max(0, Math.floor(seconds)), hours = Math.floor(whole / 3600);
  const pad = (value: number) => String(value).padStart(2, "0");
  return hours ? `${hours}:${pad(Math.floor(whole / 60) % 60)}:${pad(whole % 60)}` : `${Math.floor(whole / 60)}:${pad(whole % 60)}`;
}

export const episodeLabel = (item: Item) =>
  item.IndexNumber == null ? "" : item.ParentIndexNumber == null ? `الحلقة ${item.IndexNumber}` : `الموسم ${item.ParentIndexNumber} · الحلقة ${item.IndexNumber}`;

const LANGUAGES: Record<string, string> = {
  ara: "العربية", ar: "العربية", eng: "الإنجليزية", en: "الإنجليزية", fre: "الفرنسية", fra: "الفرنسية", fr: "الفرنسية", spa: "الإسبانية", es: "الإسبانية", ger: "الألمانية", deu: "الألمانية", de: "الألمانية",
  ita: "الإيطالية", it: "الإيطالية", jpn: "اليابانية", ja: "اليابانية", kor: "الكورية", ko: "الكورية", tur: "التركية", tr: "التركية", hin: "الهندية", hi: "الهندية", chi: "الصينية", zho: "الصينية", zh: "الصينية", rus: "الروسية", ru: "الروسية",
  por: "البرتغالية", pt: "البرتغالية", per: "الفارسية", fas: "الفارسية", urd: "الأردية", dut: "الهولندية", nld: "الهولندية", swe: "السويدية", nor: "النرويجية", dan: "الدنماركية", fin: "الفنلندية", pol: "البولندية", tha: "التايلندية", ind: "الإندونيسية", may: "الملايوية", msa: "الملايوية", heb: "العبرية", gre: "اليونانية", ell: "اليونانية", vie: "الفيتنامية", ukr: "الأوكرانية", ces: "التشيكية", cze: "التشيكية", hun: "المجرية", rum: "الرومانية", ron: "الرومانية", tam: "التاميلية", tel: "التيلوغوية", fil: "الفلبينية"
};
export const languageName = (code: string | undefined) => code ? LANGUAGES[code.toLowerCase().split("-")[0]] : undefined;
