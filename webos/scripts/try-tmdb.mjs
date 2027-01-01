// Whether TMDB takes the key in TMDB_KEY, and what it says of a known title in both languages.
// Nothing of the key is printed.
const key = (process.env.TMDB_KEY ?? "").trim();
const stop = why => { console.error(`TMDB_KEY: ${why}`); process.exit(1); };
if (!key) stop("there's none");
if (!/^[0-9a-f]{32}$/i.test(key)) stop("that isn't the API Key, which is 32 letters and digits (the long one is the Read Access Token)");

const ask = async (path, values) => {
  const answer = await fetch(`https://api.themoviedb.org/3${path}?${new URLSearchParams({ api_key: key, ...values })}`);
  if (!answer.ok) stop(`TMDB answered ${answer.status}`);
  return answer.json();
};

const { movie_results: [found] } = await ask("/find/tt1160419", { external_source: "imdb_id" });
for (const [language, letters] of [["ar-SA", /[\u0621-\u064A]/], ["en-US", /[A-Za-z]/]]) {
  const { title, overview, images } = await ask(`/movie/${found.id}`, { language, append_to_response: "images", include_image_language: language.slice(0, 2) });
  console.log(`${language}: ${title} · ${images?.posters?.length ?? 0} posters, ${images?.logos?.length ?? 0} logos\n${overview}\n`);
  if (!letters.test(overview)) stop(`no description in ${language}`);
}
