import "./hopper/platform/legacyPolyfills";
import { createRoot } from "react-dom/client";
import { Root } from "./App";
import { probeDisplayHdr } from "./hopper/platform/displayHdr";
import { loadFlexGapFallback, supportsFlexGap } from "./hopper/platform/flexGap";
import { installKeyboardTracking } from "./hopper/platform/keyboard";
import "./styles.css";
import { applyLanguage } from "./language";
import { goneWhenReady } from "./launch";
import { installRemote } from "./ui/focus";

applyLanguage();
if (!supportsFlexGap()) loadFlexGapFallback();
// Rows go out softly under the menu, where the TV is quick enough for it.
if (Number(/chrome\/(\d+)/i.exec(navigator.userAgent)?.[1]) >= 87) document.documentElement.classList.add("soft");
void probeDisplayHdr();
installKeyboardTracking();
installRemote();
createRoot(document.getElementById("root")!).render(<Root />);
goneWhenReady();
