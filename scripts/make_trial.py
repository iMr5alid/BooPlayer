#!/usr/bin/env python3
"""Makes a testers' file out of one that was built already.

    python3 scripts/make_trial.py BooPlayer.apk BooPlayer-trial.apk \\
        --server https://tv.example.com --ends 2027-02-01

Writes the server and the last day into the app's assets/trial.json, which is
empty in the project, so that neither is ever in it. An .ipa stays unsigned, as
it was. An .apk is signed again, with the key its builds are signed with.

Passwords for a key other than Android's debug key come from KEYSTORE_PASSWORD.
"""
import argparse
import datetime
import json
import os
import pathlib
import subprocess
import tempfile
import zipfile

TRIAL = "flutter_assets/assets/trial.json"


def rewrite(source: pathlib.Path, target: pathlib.Path, words: bytes) -> None:
    written = 0
    with zipfile.ZipFile(source) as old, zipfile.ZipFile(target, "w") as new:
        for entry in old.infolist():
            name = entry.filename
            if source.suffix == ".apk" and name.startswith("META-INF/") and name.endswith((".SF", ".RSA", ".EC", ".MF")):
                continue
            data = old.read(entry)
            if name.endswith(TRIAL):
                data, written = words, written + 1
            # The entry as it was keeps rights, links and what isn't packed.
            new.writestr(entry, data, compress_type=entry.compress_type)
    if written != 1:
        raise SystemExit(f"{source.name} has {written} trial files, not one. Was it built before they were added?")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("source", type=pathlib.Path)
    parser.add_argument("target", type=pathlib.Path)
    parser.add_argument("--server", required=True)
    parser.add_argument("--ends", required=True, type=datetime.date.fromisoformat)
    parser.add_argument("--keystore", type=pathlib.Path, default=pathlib.Path.home() / ".android/debug.keystore")
    given = parser.parse_args()
    words = json.dumps({"server": given.server.strip(), "ends": given.ends.isoformat()}).encode()

    if given.source.suffix != ".apk":
        rewrite(given.source, given.target, words)
        return
    sdk = pathlib.Path(os.environ["ANDROID_HOME"]) / "build-tools"
    tools = max(sdk.iterdir(), key=lambda folder: [int(part) for part in folder.name.split("-")[0].split(".")])
    with tempfile.TemporaryDirectory() as folder:
        loose, aligned = pathlib.Path(folder) / "loose.apk", pathlib.Path(folder) / "aligned.apk"
        rewrite(given.source, loose, words)
        subprocess.run([tools / "zipalign", "-P", "16", "4", loose, aligned], check=True)
        os.environ.setdefault("KEYSTORE_PASSWORD", "android")
        subprocess.run(
            [tools / "apksigner", "sign", "--ks", given.keystore, "--ks-pass", "env:KEYSTORE_PASSWORD", "--out", given.target, aligned],
            check=True,
        )


if __name__ == "__main__":
    main()
