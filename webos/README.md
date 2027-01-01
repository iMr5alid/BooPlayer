# Boa for LG TVs

The TV app for webOS 5 and later (LG's sets from 2020 on). It signs in with Emby Connect or a server's
address, and plays from an Emby server.

```
npm install
npm test
npm run dev        # in a browser, with the arrow keys, Enter and Escape as the remote
npm run package    # release/com.booplayer.tv_<version>_all.ipk
```

To install the file, turn on Developer Mode on the TV and add the TV with `npx ares-setup-device`, then
run `npx ares-install release/*.ipk -d <name>`.

How a film is played is decided in `src/player/profile.ts` and `plan.ts`: as it is, then with the picture
untouched in another wrapping, and a converted picture last. `NOTICE.md` lists the work of others in here.

## What films and shows are about

Descriptions follow the app's language and come from TMDB, as do Arabic names, posters and logos for who
turns them on. It takes a key: `TMDB_KEY=… npm run package` (on GitHub the secret `TMDB_KEY`, used by the
`lg` build, which `scripts/try-tmdb.mjs` tries first). Without one, titles stay as the server has them.

The award winners come from Wikidata. `src/winners.json` goes with the app and is made anew by
`npx vite-node scripts/winners.ts`; the app asks for the last two years itself once a week.

## A build for testers

`VITE_TRIAL_SERVER=https://… VITE_TRIAL_ENDS=2027-02-01 npm run build` makes one that opens that server alone, with a code that is the name and the password of an account on it, and closes on that day.
