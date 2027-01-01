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

## A build for testers

`VITE_TRIAL_SERVER=https://… VITE_TRIAL_ENDS=2027-02-01 npm run build` makes one that opens that server alone, with a code that is the name and the password of an account on it, and closes on that day.
