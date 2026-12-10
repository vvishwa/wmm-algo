import type { Metadata } from "next";
import type { ReactNode } from "react";

import "./globals.css";

export const metadata: Metadata = {
  title: "Geomagnetic point",
  description:
    "Resolve an address and compute declination and the geomagnetic field from a World Magnetic Model epoch or IGRF-14.",
};

export default function RootLayout({ children }: { children: ReactNode }) {
  return (
    <html lang="en">
      <body>{children}</body>
    </html>
  );
}
