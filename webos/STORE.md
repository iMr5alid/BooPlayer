# Before this app goes to LG's store

What LG's review asks for and where others were held up, gathered on 2027-01-01 from Hopper's
store milestone (issues #19 to #25 and #59 to #65 in `wjbeckett/hopper-webos`, which went through
LG's App Self Checklist v5.0) and from Jellyfin's (`jellyfin/jellyfin-webos` #28 and #69). LG's own
pages couldn't be read from here, so check the list against the checklist's current version.

## There already

- Back on Home hands over to the TV, which shows its own way out (items 11 and 37).
- Everything lights up under the Magic Remote's pointer, and its wheel scrolls (7, 27 to 30).
- Playback stops when the app is hidden, keeps its place and goes on after (3, 13, 14).
- An ended sign-in leads back to the sign-in page.
- No text under 20 px, and main buttons over 75 px.
- `requiredACG` in `appinfo.json`.

## Still missing

- [ ] A way in without an account: a library of free clips, short enough to try resuming, in H.264
      and AAC so that nothing needs converting. Hopper and Jellyfin both gave LG a server to test on.
- [ ] English. The app speaks Arabic alone, and whoever reviews it has to be able to read it.
- [ ] A privacy policy at an address of its own, and a page to reach the seller.
- [ ] LG's two documents, the self checklist and the UX scenario. An app isn't reviewed without them.
- [ ] Every item tried on a real TV: unplugging it mid-play, turning it off and on, a lost
      connection, a slow one (512 kbps to 17.5 Mbps).
- [ ] The listing says that the app has no content of its own and only opens the viewer's server,
      and uses no name or logo of Emby's as if it were theirs.
- [ ] Nothing of the testers' build in it.
