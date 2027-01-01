# AetherEngine, as built into this app

The player engine of the iPhone, iPad and Apple TV apps. It is
[AetherEngine](https://github.com/superuser404notfound/AetherEngine) by Vincent
Herbst and its contributors, under LGPL-3.0 with an App Store exception (see
`LICENSE`), taken from
[RadicalMuffinMan's fork](https://github.com/RadicalMuffinMan/AetherEngine) at
`59b77d1dc5d307fb3cb6a03cb0f6c182a1b773db`, which adds client certificates.

Changed here, all of it ported from
[Silo's fork](https://github.com/Silo-Server/AetherEngine), under the same
license:

- `AetherEngine.prepareDisplay(for:options:)` starts a television's change into
  HDR, Dolby Vision or the film's frame rate before `load()`.
- A source that is lost for good ends the session only once the media already
  stored runs low, so a film plays on through an outage.
- ASS and SSA events of zero length are skipped, and a prepared second subtitle
  keeps its styling.
- HLS timing across a timeline gap in an encrypted stream.
- Smaller memory and speed changes: the display controller's refresh rate
  sampling, cue markup in one pass, the I-frame cache's cap, log redaction.

Left out: the command line tool, the SMB source, the optional decoders behind
upstream's package traits, the documentation, and all tests but those of the
changes above.
