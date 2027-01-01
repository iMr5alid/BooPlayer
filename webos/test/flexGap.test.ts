import { expect, it } from "vitest";
import { flexGapFallback } from "../src/hopper/platform/flexGapFallback";

const flat = (css: string, side: "rtl" | "ltr") => flexGapFallback(css, side).replace(/\s+/g, " ");

it("rows on a TV without flex gap are spaced from the side they start on", () => {
  expect(flat(".a{display:flex;gap:8px}", "rtl")).toBe(".a > * + * { margin-right: 8px }");
  expect(flat(".a{display:flex;gap:8px}", "ltr")).toBe(".a > * + * { margin-left: 8px }");
  expect(flat(".a{display:flex;gap:8px;flex-direction:row-reverse}", "rtl")).toBe(".a > * + * { margin-left: 8px }");
  expect(flat(".a{display:flex;gap:8px;direction:ltr}", "rtl")).toBe(".a > * + * { margin-left: 8px }");
  expect(flat(".a{display:flex;gap:8px;flex-direction:column}", "rtl")).toBe(".a > * + * { margin-top: 8px }");
});
