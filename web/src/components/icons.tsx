// A small set of line icons on a 20px grid with one stroke width, so they read as one family.

import type { SVGProps } from "react";

const PATHS = {
  gauge: "M3.5 13.5a6.5 6.5 0 1 1 13 0M10 13.5l3-4.5M3.5 16.5h13",
  calendar: "M4 5.5h12v11H4zM4 9h12M7.5 3.5v3.5M12.5 3.5v3.5M7 12h2M11 12h2M7 14.5h2",
  bars: "M4 16.5h12M5.5 16.5v-5M9 16.5V5M12.5 16.5v-7.5M16 16.5V8",
  plug: "M7 3.5v4M13 3.5v4M5 7.5h10v2.5a5 5 0 0 1-10 0zM10 15v2.5",
  spark: "M10 3v3M10 14v3M3 10h3M14 10h3M5.2 5.2l2.1 2.1M12.7 12.7l2.1 2.1M5.2 14.8l2.1-2.1M12.7 7.3l2.1-2.1",
  plus: "M10 4.5v11M4.5 10h11",
  close: "M5.5 5.5l9 9M14.5 5.5l-9 9",
  left: "M12 5l-5 5 5 5",
  right: "M8 5l5 5-5 5",
  down: "M5 8l5 5 5-5",
  sun: "M10 6.5a3.5 3.5 0 1 1 0 7 3.5 3.5 0 0 1 0-7zM10 2.5v1.5M10 16v1.5M2.5 10H4M16 10h1.5M4.7 4.7l1 1M14.3 14.3l1 1M4.7 15.3l1-1M14.3 5.7l1-1",
  moon: "M15.5 12.5A6 6 0 0 1 7.5 4.5a6 6 0 1 0 8 8z",
  system: "M3.5 4.5h13v9h-13zM7.5 16.5h5M10 13.5v3",
  trash: "M4.5 6h11M8 6V4.5h4V6M6 6l.7 10h6.6L14 6M8.5 9v4.5M11.5 9v4.5",
  upload: "M10 13V4M6.5 7.5L10 4l3.5 3.5M4 13v3h12v-3",
  check: "M4.5 10.5l3.5 3.5 7.5-8",
  info: "M10 9v5M10 6.2v.1M10 2.8a7.2 7.2 0 1 1 0 14.4 7.2 7.2 0 0 1 0-14.4z",
  alert: "M10 7.5v4M10 14v.1M8.6 3.8L2.9 14a1.6 1.6 0 0 0 1.4 2.4h11.4a1.6 1.6 0 0 0 1.4-2.4L11.4 3.8a1.6 1.6 0 0 0-2.8 0z",
  arrow: "M6 14l8-8M7.5 6H14v6.5",
  undo: "M5.5 8.5H12a4 4 0 0 1 0 8H8M8.5 5.5l-3 3 3 3",
  household: "M3.5 9L10 4l6.5 5M5.5 8v8.5h9V8M8.5 16.5v-4h3v4",
} as const;

export type IconName = keyof typeof PATHS;

export function Icon({ name, size = 18, ...rest }: { name: IconName; size?: number } & SVGProps<SVGSVGElement>) {
  return (
    <svg
      viewBox="0 0 20 20"
      width={size}
      height={size}
      fill="none"
      stroke="currentColor"
      strokeWidth={1.6}
      strokeLinecap="round"
      strokeLinejoin="round"
      aria-hidden="true"
      focusable="false"
      className="icon"
      {...rest}
    >
      <path d={PATHS[name]} />
    </svg>
  );
}

/** The Voltix mark: a meter window with a bolt for a needle. */
export function BrandMark({ size = 30 }: { size?: number }) {
  return (
    <svg viewBox="0 0 32 32" width={size} height={size} aria-hidden="true" className="brand-mark">
      <rect width="32" height="32" rx="9" className="brand-mark-plate" />
      <path d="M7 21a9 9 0 0 1 18 0" className="brand-mark-arc" fill="none" strokeWidth="2" strokeLinecap="round" />
      <path d="M17.6 8.5 12 17.2h3.6l-1.3 6.3 6-9.1h-3.7l1-5.9z" className="brand-mark-bolt" />
    </svg>
  );
}
