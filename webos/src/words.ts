/** Every word on the screen. */
import { TICKS, type Item } from "./emby/types";
import { rtl } from "./language";
import { outsideGenre } from "./trends";

const ar = {
  home: "الرئيسية", search: "بحث", explore: "استكشاف", libraries: "المكتبات", settings: "الإعدادات",
  watching: "متابعة المشاهدة", added: "أُضيف حديثًا", newMovies: "أحدث الأفلام", newSeries: "أحدث المسلسلات", forYou: "مختارات لك", everyDay: "يتغيّر كل يوم",
  topMovies: "أفضل 10 أفلام هذا الأسبوع", topSeries: "أفضل 10 مسلسلات هذا الأسبوع", platforms: "المنصات", genres: "التصنيفات", myList: "قائمتي",
  bestMovies: "أعلى الأفلام تقييمًا", bestSeries: "أعلى المسلسلات تقييمًا",
  play: "تشغيل", resume: "متابعة", details: "التفاصيل", addToList: "أضف لقائمتي", inList: "في قائمتي", removeFromList: "إزالة من قائمتي",
  watched: "شوهد", markWatched: "تحديد كمُشاهَد", markUnwatched: "تحديد كغير مُشاهَد", fromStart: "من البداية", all: "عرض الكل",
  seasons: "المواسم", episodes: "الحلقات", cast: "طاقم التمثيل", similar: "محتوى مشابه", version: "النسخة", openSeries: "فتح المسلسل",
  movie: "فيلم", series: "مسلسل", person: "شخص", next: "التالي",
  surprise: "فاجئني", surpriseWhat: "وش تبي تشوف؟", surpriseTime: "كم عندك وقت؟", surpriseStarted: "مسلسل جديد، أو تكمل اللي بديته؟", surpriseFeel: "وش تبي تحس فيه؟", either: "أيّ منهما",
  shortFilm: "أقل من 90 دقيقة", shortNote: "مشاهدة سريعة", normalFilm: "نحو ساعتين", normalNote: "سهرة أفلام معتادة", longFilm: "فيلم ملحمي", longNote: "لا مانع من الأفلام الطويلة", noMatter: "لا يهم", anyLength: "أي مدة",
  startNew: "بدء مسلسل جديد", keepWatching: "متابعة المشاهدة", anyFeeling: "أي شي", pickedForYou: "اخترناه لك", closest: "الأقرب تطابقًا", another: "غيره", startOver: "البدء من جديد", nothingToPick: "لا توجد خيارات متاحة",
  feelThrills: "إثارة", feelLaughs: "ضحك", feelRush: "حماس", feelMystery: "غموض", feelScares: "خوف", feelRomance: "رومانسية", feelMoved: "قصة تأثر فيك", feelOtherWorld: "عالم ثاني", feelAdventure: "مغامرة", feelFamily: "جو عائلي", feelCurious: "فضول",
  otherTitle: "يوجد في هذا العمل خصائص غير مدعومة في جهازك", otherNone: "ابحث عن نسخة أخرى من العمل، أو شاهده بجودة أقل", otherNow: "انتقل الآن", otherLower: "شاهده بجودة أقل", cancel: "إلغاء",
  qualityWarn: "لا ننصح بهذا الخيار", qualityWarnNote: "قد يؤثر على تجربة مشاهدتك وتزامن الترجمة. يرجى الإبقاء على الخيار الأصلي.", qualityKeep: "أبقِ الأصلي", qualityIgnore: "تجاهل",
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
  on: "مفعّل", exit: "الخروج من التطبيق؟",
  signedOut: "انتهى تسجيل الدخول. ادخل من جديد.", addedToList: "أُضيف لقائمتك", goneFromList: "أُزيل من قائمتك", notWatched: "غير مُشاهَد", onlyUnwatched: "غير المُشاهَد",
  sortAdded: "الأحدث إضافة", sortName: "الاسم", sortYear: "سنة الإصدار", sortRating: "التقييم", sortRandom: "عشوائي",
  movies: "أفلام", seriesMany: "مسلسلات", people: "أشخاص", noSubtitles: "بدون ترجمة", model: "الموديل",
  subtitleFailed: "تعذّر تحميل الترجمة", slow: "الاتصال بطيء. تقدر تخفف الجودة من زر الجودة", outsideFile: "ملف خارجي", usual: "عادية",
  direct: "تشغيل مباشر", remux: "الصورة الأصلية", converted: "جودة محوّلة", time: "الوقت", pause: "إيقاف مؤقت", inTime: "متزامنة مع الفيديو",
  small: "صغير", medium: "متوسط", large: "كبير", larger: "أكبر", huge: "ضخم", white: "أبيض", yellow: "أصفر", gold: "ذهبي", blue: "أزرق فاتح", grey: "رمادي",
  none: "بدون", light: "خفيفة", middle: "متوسطة", black: "سوداء", atFoot: "أسفل الشاشة", normal: "عادي", bitHigher: "أعلى قليلًا", higher: "أعلى",
  stereo: "ستيريو", mono: "مونو", forced: "إجبارية",
  awardMovies: "أفلام حائزة/على جوائز", awardSeries: "مسلسلات حائزة/على جوائز",
  pressAgain: "اضغط مرة ثانية لصفحة العمل", noAbout: "ما له وصف بعد.",
  popularNow: "الرائج الآن", show: "العرض", appLanguage: "لغة التطبيق", arabicTitles: "عناوين وبوسترات وشعارات عربية",
  versionsHere: "متوفر بـ",
  heavyTitle: "التنقل ثقيل على شاشتك؟", heavyNote: "لاحظنا إن شاشتك تتأخر وقت تكبير البوسترات. جرّب وضع الأداء، وتقدر تغيّره متى ما تبي من الإعدادات. جودة الأفلام والمسلسلات ما تتأثر.",
  growKeep: "خله مثل ما هو", slowTitle: "واجهت ثقل بالتنقل داخل التطبيق؟", slowSetting: "واجهت ثقل بالتنقل داخل التطبيق؟ اضغط هنا",
  slowNote: "البوسترات تكبر وأنت تتنقل بينها، وهذا ممكن يثقل على بعض الشاشات. إذا التنقل سريع عندك، لا تغيّر شي.\n\nهذا للتنقل فقط: ما يغيّر جودة الأفلام والمسلسلات، ولا يحل تعليق الفيديو.",
  performanceOn: "وضع الأداء", performanceFull: "تفعيل وضع الأداء بالكامل", performanceFullNote: "بدون تكبير للبوسترات، والصفحات أخف. هذا الأسرع.",
  performanceTop: "تفعيل وضع الأداء مع تكبير قوائم التوب", performanceTopNote: "البوسترات تكبر في قوائم التوب فقط، والصفحات أخف.",
  performanceOff: "الوضع العادي", performanceOffNote: "كل البوسترات تكبر وأنت تتنقل.",
  titleSource: "معلومات الأعمال وصورها من TMDB. التطبيق غير معتمد من TMDB ولا تابع له.",
  findSubtitle: "البحث عن ترجمة", searchingSubtitles: "نبحث عن ترجمة…", fetchingSubtitle: "ننزّل الترجمة…", subtitleReady: "الترجمة جاهزة", subtitleOnItsWay: "نزلت الترجمة، وتظهر بعد لحظات",
  otherLanguage: "لغة ثانية", perfectMatch: "مطابقة للملف", byMachine: "ترجمة آلية", searchFailed: "تعذّر البحث عن ترجمة. جرّب بعد شوي.", fetchFailed: "تعذّر تنزيل الترجمة. جرّب غيرها.", noSubtitleRight: "حسابك ما عنده صلاحية تنزيل الترجمة. فعّلها من إعدادات المستخدم في Emby."
};

const en: Record<keyof typeof ar, string> = {
  home: "Home", search: "Search", explore: "Explore", libraries: "Libraries", settings: "Settings",
  watching: "Continue watching", added: "Recently added", newMovies: "New movies", newSeries: "New shows", forYou: "Picked for you", everyDay: "New every day",
  topMovies: "Top 10 films this week", topSeries: "Top 10 shows this week", platforms: "Platforms", genres: "Genres", myList: "My list",
  bestMovies: "Highest rated films", bestSeries: "Highest rated shows",
  play: "Play", resume: "Resume", details: "Details", addToList: "Add to my list", inList: "In my list", removeFromList: "Remove from my list",
  watched: "Watched", markWatched: "Mark as watched", markUnwatched: "Mark as unwatched", fromStart: "From the start", all: "See all",
  seasons: "Seasons", episodes: "Episodes", cast: "Cast", similar: "More like this", version: "Version", openSeries: "Open the show",
  movie: "Film", series: "Show", person: "Person", next: "Next",
  surprise: "Surprise me", surpriseWhat: "What do you want to watch?", surpriseTime: "How much time do you have?", surpriseStarted: "A new show, or one you started?", surpriseFeel: "What do you want to feel?", either: "Either",
  shortFilm: "Under 90 minutes", shortNote: "Something quick", normalFilm: "About 2 hours", normalNote: "A normal movie night", longFilm: "An epic", longNote: "Long ones welcome", noMatter: "Doesn't matter", anyLength: "Any length",
  startNew: "Start something new", keepWatching: "Keep watching", anyFeeling: "Anything", pickedForYou: "Picked for you", closest: "Closest match", another: "Another one", startOver: "Start over", nothingToPick: "Nothing to pick from",
  feelThrills: "Thrills", feelLaughs: "Laughs", feelRush: "Action", feelMystery: "Mystery", feelScares: "Scares", feelRomance: "Romance", feelMoved: "To be moved", feelOtherWorld: "Another world", feelAdventure: "Adventure", feelFamily: "Family time", feelCurious: "Curiosity",
  otherTitle: "This title has features your device doesn't support", otherNone: "Look for another version of it, or watch it in lower quality", otherNow: "Go now", otherLower: "Watch in lower quality", cancel: "Cancel",
  qualityWarn: "We don't recommend this", qualityWarnNote: "It may affect your viewing and the timing of subtitles. Please keep the original quality.", qualityKeep: "Keep the original", qualityIgnore: "Ignore",
  subtitles: "Subtitles", audio: "Audio", quality: "Quality", speed: "Speed", chapters: "Scenes", off: "Off", original: "Original", more: "More", less: "Less", close: "Close",
  timing: "Subtitle timing", timingHelp: "Left and right 500 ms, up and down 100", reset: "Reset", look: "Subtitle style",
  nextEpisode: "Next episode", watchNow: "Watch now", dismiss: "No, thanks", skipIntro: "Skip intro", skipRecap: "Skip recap", skipCredits: "Skip credits",
  lowered: "The quality was lowered to suit this TV", cantPlay: "This video can't be played", cantPlayHelp: "This TV doesn't support the file, and the server couldn't convert it.", stopped: "The stream stopped before the end", tryAgain: "Try again", back: "Back",
  nothing: "Nothing here yet", noResults: "No results", searchHint: "Search for a film, a show or an actor", loadFailed: "The server can't be reached",
  trialCode: "Trial code", trialCodeHelp: "Enter the code you were given", enter: "Enter",
  wrongTrialCode: "This code is wrong or has ended. Check it and try again.", trialNoAnswer: "The library isn't answering right now. Try again in a moment.",
  trialOver: "The trial has ended", trialThanks: "Thanks for trying the app.",
  signIn: "Sign in", connect: "Emby Connect", withCode: "Sign in with a code on your phone", withPassword: "Sign in with email and password", byAddress: "Sign in with a server address",
  email: "Email or user name", userName: "User name", password: "Password", address: "Server address", codeHelp: "Open this address on your phone and enter the code", codeWaiting: "Waiting for the code to be confirmed…", pickServer: "Choose a server",
  wrongPassword: "The email or the password is wrong", noInternet: "Emby Connect can't be reached. Check the TV's internet connection.", unreachable: "The server can't be reached", noServers: "No servers are linked to this account", working: "One moment…",
  nameQuestion: "What's your name?", pickAvatar: "Pick the avatar that suits you", welcome: "Welcome,", skip: "Skip", save: "Save", continue: "Continue", yourName: "Your name",
  me: "You", changeMe: "Change name and avatar", signOut: "Sign out", signOutAsk: "Sign out on this TV?", yes: "Yes", no: "No",
  calendar: "Calendar", recent: "Recently watched", today: "Today",
  play_: "Playback", autoNext: "Play the next episode by itself", autoSkip: "Skip intros by itself", maxQuality: "Highest quality", maxQualityNote: "Original plays the file as it is, without converting", audioLanguage: "Preferred audio language", subtitleLanguage: "Preferred subtitle language", asFile: "As in the file",
  size: "Size", color: "Color", background: "Background", position: "Position", font: "Font", bold: "Bold",
  sample: "This is how subtitles will look", account: "Account", server: "Server", tv: "This TV", check: "What this TV supports", supported: "Supported", notSupported: "Not supported", appVersion: "App version",
  on: "On", exit: "Leave the app?",
  signedOut: "Your sign-in has ended. Please sign in again.", addedToList: "Added to your list", goneFromList: "Removed from your list", notWatched: "Unwatched", onlyUnwatched: "Unwatched",
  sortAdded: "Newest", sortName: "Name", sortYear: "Release year", sortRating: "Rating", sortRandom: "Random",
  movies: "Films", seriesMany: "Shows", people: "People", noSubtitles: "No subtitles", model: "Model",
  subtitleFailed: "The subtitles couldn't be loaded", slow: "The connection is slow. You can lower the quality from the quality button", outsideFile: "External file", usual: "Normal",
  direct: "Direct play", remux: "Original picture", converted: "Converted", time: "Time", pause: "Pause", inTime: "In time with the video",
  small: "Small", medium: "Medium", large: "Large", larger: "Larger", huge: "Huge", white: "White", yellow: "Yellow", gold: "Gold", blue: "Light blue", grey: "Grey",
  none: "None", light: "Light", middle: "Medium", black: "Black", atFoot: "Foot of the screen", normal: "Normal", bitHigher: "A bit higher", higher: "Higher",
  stereo: "Stereo", mono: "Mono", forced: "Forced",
  awardMovies: "Award-winning/movies", awardSeries: "Award-winning/shows",
  pressAgain: "Press again for its page", noAbout: "No description yet.",
  popularNow: "Trending now", show: "Display", appLanguage: "App language", arabicTitles: "Arabic titles, posters and logos",
  versionsHere: "Available in",
  heavyTitle: "Is moving around slow?", heavyNote: "Your TV falls behind while posters get larger. Try the performance mode, and change it in Settings at any time. The quality of films and shows stays the same.",
  growKeep: "Keep it as it is", slowTitle: "Is moving around slow?", slowSetting: "Is moving around the app slow? Press here",
  slowNote: "Posters get larger as you move between them, which can be too much for some TVs. If moving around is fast here, leave this alone.\n\nIt's only about moving around: it doesn't change the quality of films and shows, nor help a video that stops to load.",
  performanceOn: "Performance mode", performanceFull: "Full performance mode", performanceFullNote: "Posters stay the same size, and pages are lighter. The fastest.",
  performanceTop: "Performance mode, but top lists still grow", performanceTopNote: "Posters get larger in the top lists only, and pages are lighter.",
  performanceOff: "Normal", performanceOffNote: "Every poster gets larger as you move.",
  titleSource: "This product uses the TMDB API but is not endorsed or certified by TMDB.",
  findSubtitle: "Find subtitles", searchingSubtitles: "Looking for subtitles…", fetchingSubtitle: "Getting the subtitles…", subtitleReady: "The subtitles are ready", subtitleOnItsWay: "The subtitles are downloaded and will show in a moment",
  otherLanguage: "Another language", perfectMatch: "Matches this file", byMachine: "Machine translated", searchFailed: "Subtitles couldn't be searched for. Try again in a moment.", fetchFailed: "These subtitles couldn't be downloaded. Try others.", noSubtitleRight: "Your account isn't allowed to download subtitles. It's a setting of the user in Emby."
};

export { rtl };
export const t = rtl ? ar : en;

const some = (value: number, one: string, two: string, few: string, many: string) =>
  value === 1 ? one : value === 2 ? two : value % 100 >= 3 && value % 100 <= 10 ? `${value} ${few}` : `${value} ${many}`;

export const titlesIn = (value: number) => rtl ? some(value, "عمل واحد", "عملان", "أعمال", "عملًا") : value === 1 ? "1 title" : `${value} titles`;
export const seasonsIn = (value: number) => rtl ? some(value, "موسم واحد", "موسمان", "مواسم", "موسمًا") : value === 1 ? "1 season" : `${value} seasons`;
export const becauseOf = (name: string) => rtl ? `لأنك شاهدت ${name}` : `Because you watched ${name}`;
export const otherMoving = (quality: string) => rtl ? `سيتم نقلك لنسخة ${quality} من العمل` : `Taking you to the ${quality} version`;
export const otherThere = (quality: string) => rtl ? `للعمل نسخة أخرى ${quality} بإمكانك المشاهدة من خلالها` : `There is a ${quality} version you can watch`;
export const otherGo = (quality: string) => rtl ? `شاهد نسخة ${quality}` : `Watch the ${quality} version`;
export const noneFoundIn = (language: string) => rtl ? `ما لقينا ترجمة · ${language}` : `No subtitles found · ${language}`;
const AWARD_NAMES: Record<string, [ar: string, en: string]> = {
  oscar: ["أوسكار", "Oscar"], bafta: ["بافتا", "BAFTA"], globe: ["غولدن غلوب", "Golden Globe"], globeTv: ["غولدن غلوب", "Golden Globe"],
  critics: ["اختيار النقاد", "Critics' Choice"], palm: ["السعفة الذهبية", "Palme d'Or"], emmy: ["إيمي", "Emmy"]
};
export const awardName = (award: string) => AWARD_NAMES[award]?.[rtl ? 0 : 1] ?? "";
export const sceneName = (at: number) => rtl ? `المشهد ${at}` : `Scene ${at}`;
export const endsAt = (hour: string) => rtl ? `ينتهي ${hour}` : `Ends at ${hour}`;
export const shifted = (by: number, seconds: string) =>
  by === 0 ? t.inTime : rtl ? `${by > 0 ? "تتأخر" : "تتقدّم"} ${seconds} ثانية` : `${seconds} seconds ${by > 0 ? "later" : "earlier"}`;

/** A length as people say it: ١ س ٢٠ د. */
export function length(ticks: number | undefined): string {
  const minutes = Math.round((ticks ?? 0) / TICKS / 60);
  if (minutes < 1) return "";
  const hours = Math.floor(minutes / 60), rest = minutes % 60;
  return [hours && (rtl ? `${hours} س` : `${hours}h`), rest && (rtl ? `${rest} د` : `${rest}m`)].filter(Boolean).join(" ");
}

export function clock(seconds: number): string {
  const whole = Math.max(0, Math.floor(seconds)), hours = Math.floor(whole / 3600);
  const pad = (value: number) => String(value).padStart(2, "0");
  return hours ? `${hours}:${pad(Math.floor(whole / 60) % 60)}:${pad(whole % 60)}` : `${Math.floor(whole / 60)}:${pad(whole % 60)}`;
}

export function episodeLabel(item: Item): string {
  const { IndexNumber: episode, ParentIndexNumber: season } = item;
  if (episode == null) return "";
  const last = rtl ? `الحلقة ${episode}` : `Episode ${episode}`;
  return season == null ? last : `${rtl ? "الموسم" : "Season"} ${season} · ${last}`;
}
/** A season by its number, unless it has a name of its own. */
export function seasonName({ Name, IndexNumber: number }: Pick<Item, "Name" | "IndexNumber">): string {
  if (number === 0 && /^(specials?|season 0|الموسم 0|حلقات خاصة)$/i.test(Name.trim())) return rtl ? "حلقات خاصة" : "Specials";
  return number != null && /^(season|الموسم)\s*\d+$/i.test(Name.trim()) ? `${rtl ? "الموسم" : "Season"} ${number}` : Name;
}
export const shortEpisode = (item: Item) => rtl ? `م${item.ParentIndexNumber ?? 1} ح${item.IndexNumber}` : `S${item.ParentIndexNumber ?? 1} E${item.IndexNumber}`;

const GENRES: Record<string, string> = {
  "Sci-Fi": "خيال علمي", "Reality-TV": "تلفزيون الواقع", "Talk-Show": "برامج حوارية", "Game-Show": "مسابقات", Animation: "رسوم متحركة", Documentary: "وثائقي", Action: "أكشن", Adventure: "مغامرات",
  Biography: "سيرة ذاتية", Comedy: "كوميديا", Crime: "جريمة", Family: "عائلي", Fantasy: "فانتازيا", History: "تاريخي", Horror: "رعب", Mystery: "غموض", Romance: "رومانسي", Sport: "رياضة",
  Thriller: "إثارة", War: "حرب", Western: "غرب أمريكي", Drama: "دراما", Music: "موسيقى", Politics: "سياسة", News: "أخبار", Soap: "مسلسلات طويلة", Short: "أفلام قصيرة", "TV Movie": "أفلام تلفزيونية"
};
/** The ones the outside lists don't have. */
const MORE_GENRES: [RegExp, string][] = [[/^music(al)?$|موسيق/i, "Music"], [/politic|سياس/i, "Politics"], [/^news$|أخبار/i, "News"], [/^soap$/i, "Soap"], [/^short$/i, "Short"], [/^tv.?movie$/i, "TV Movie"]];
/** A genre in the app's language, however the server files it. One that isn't known keeps its name. */
export function genreName(name: string | undefined): string | undefined {
  if (!name || rtl === /[\u0621-\u064A]/.test(name)) return name;
  // "Action & Adventure" and "Sci-Fi & Fantasy" are two at once.
  const parts = name.split(/\s*&\s*|\s*\/\s*/).map(part => MORE_GENRES.find(([words]) => words.test(part))?.[1] ?? outsideGenre(part, "series"));
  if (parts.some(part => !part)) return name;
  return parts.map(part => rtl ? GENRES[part!] : part).join(rtl ? " و" : " & ");
}

const LANGUAGES: Record<string, string> = {
  ara: "العربية", ar: "العربية", eng: "الإنجليزية", en: "الإنجليزية", fre: "الفرنسية", fra: "الفرنسية", fr: "الفرنسية", spa: "الإسبانية", es: "الإسبانية", ger: "الألمانية", deu: "الألمانية", de: "الألمانية",
  ita: "الإيطالية", it: "الإيطالية", jpn: "اليابانية", ja: "اليابانية", kor: "الكورية", ko: "الكورية", tur: "التركية", tr: "التركية", hin: "الهندية", hi: "الهندية", chi: "الصينية", zho: "الصينية", zh: "الصينية", rus: "الروسية", ru: "الروسية",
  por: "البرتغالية", pt: "البرتغالية", per: "الفارسية", fas: "الفارسية", urd: "الأردية", dut: "الهولندية", nld: "الهولندية", swe: "السويدية", nor: "النرويجية", dan: "الدنماركية", fin: "الفنلندية", pol: "البولندية", tha: "التايلندية", ind: "الإندونيسية", may: "الملايوية", msa: "الملايوية", heb: "العبرية", gre: "اليونانية", ell: "اليونانية", vie: "الفيتنامية", ukr: "الأوكرانية", ces: "التشيكية", cze: "التشيكية", hun: "المجرية", rum: "الرومانية", ron: "الرومانية", tam: "التاميلية", tel: "التيلوغوية", fil: "الفلبينية"
};
const ENGLISH: Record<string, string> = {
  ara: "Arabic", ar: "Arabic", eng: "English", en: "English", fre: "French", fra: "French", fr: "French", spa: "Spanish", es: "Spanish", ger: "German", deu: "German", de: "German",
  ita: "Italian", it: "Italian", jpn: "Japanese", ja: "Japanese", kor: "Korean", ko: "Korean", tur: "Turkish", tr: "Turkish", hin: "Hindi", hi: "Hindi", chi: "Chinese", zho: "Chinese", zh: "Chinese", rus: "Russian", ru: "Russian",
  por: "Portuguese", pt: "Portuguese", per: "Persian", fas: "Persian", urd: "Urdu", dut: "Dutch", nld: "Dutch", swe: "Swedish", nor: "Norwegian", dan: "Danish", fin: "Finnish", pol: "Polish", tha: "Thai", ind: "Indonesian", may: "Malay", msa: "Malay", heb: "Hebrew", gre: "Greek", ell: "Greek", vie: "Vietnamese", ukr: "Ukrainian", ces: "Czech", cze: "Czech", hun: "Hungarian", rum: "Romanian", ron: "Romanian", tam: "Tamil", tel: "Telugu", fil: "Filipino"
};
export function languageName(code: string | undefined): string | undefined {
  const short = code?.toLowerCase().split("-")[0];
  if (!short) return undefined;
  return (rtl ? LANGUAGES : ENGLISH)[short];
}

/** The half in the app's language, where a server says the same thing twice: "Subtitle synced | تمت المزامنة". */
export function oneLanguage(words: string): string {
  const parts = words.split(/\s*\|\s*/), arabic = (part: string) => /[\u0600-\u06FF]/.test(part);
  if (parts.length !== 2 || arabic(parts[0]) === arabic(parts[1])) return words.trim();
  const [kept, other] = arabic(parts[0]) === rtl ? parts : [parts[1], parts[0]];
  // How far along it is may only be written once.
  const done = /\d{1,3}\s?[%٪]/.exec(other)?.[0];
  return !done || /\d{1,3}\s?[%٪]/.test(kept) ? kept.trim() : `${kept.trim()} ${done}`;
}
