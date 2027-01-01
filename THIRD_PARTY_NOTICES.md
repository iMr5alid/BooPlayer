# What this app is built from

This app is a changed version of Moonfin with parts of Silo in it. All of it is
free software, so anyone who gets the app may also have its full source code.

| Part | From | License |
| --- | --- | --- |
| The app | [Moonfin](https://github.com/Moonfin-Client/Moonfin-Core) | GPL-3.0-or-later, see `LICENSE` |
| Reading a film over several connections (`ParallelRangeSource.kt`), timing ALAC in Matroska (`MatroskaAlacTrackOutput.kt`), the Arabic subtitle face (`ArabicSubtitleFace.kt`) skipping damaged video (`DamagedVideoPolicy.kt`), reading a film's index from memory (`SmallReadDataSource.kt`), HDR10+ beside Dolby Vision (`Hdr10PlusSei.kt`), other speeds through a receiver (`SpeedAudioPolicy.kt`) and a picture frozen after a pause (`FrozenPictureWatch.kt`), rewritten for this player | [Silo for Android](https://github.com/Silo-Server/silo-android) | AGPL-3.0-or-later |
| `packages/AetherEngine`, the player engine on iPhone, iPad and Apple TV, changed | [AetherEngine](https://github.com/superuser404notfound/AetherEngine), by way of [RadicalMuffinMan's fork](https://github.com/RadicalMuffinMan/AetherEngine), with parts of [Silo's fork](https://github.com/Silo-Server/AetherEngine) | LGPL-3.0 with an App Store exception, see `LICENSE` beside it |
| `noto_sans_arabic_subtitle.ttf`, Noto Sans Arabic cut down to Arabic | [Noto](https://github.com/notofonts/arabic), by way of Silo | SIL Open Font License 1.1, see `noto_arabic_license.txt` beside it |
| `IBMPlexSansArabic-*.ttf`, the interface's font | [IBM Plex](https://github.com/IBM/plex) | SIL Open Font License 1.1, see `IBMPlexSansArabic-LICENSE.txt` beside it |
| `assets/icons/phosphor/` | [Phosphor Icons](https://github.com/phosphor-icons/core) | MIT, see `PHOSPHOR-LICENSE.txt` beside it |
| `assets/avatars/` | "Adventurer" by [Lisa Wischofsky](https://www.figma.com/community/file/1184595184137881796), changed | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/), see `ADVENTURER-LICENSE.txt` beside it |

The GPL and the AGPL can be combined (section 13 of each). Moonfin's and Silo's
names and logos belong to their owners.
