import type { Metadata, Viewport } from "next";
import { Geist, Geist_Mono } from "next/font/google";
import "./globals.css";

const geistSans = Geist({
  variable: "--font-geist-sans",
  subsets: ["latin"],
});

const geistMono = Geist_Mono({
  variable: "--font-geist-mono",
  subsets: ["latin"],
});

export const metadata: Metadata = {
  title: "Ambara",
  description: "What to wear today and tomorrow, from your own closet and your own weather.",
};

// the sky reaches under a phone's notch and home bar; the pages pad themselves
export const viewport: Viewport = { width: "device-width", initialScale: 1, viewportFit: "cover" };

// The system's dark theme before the first paint, not once the page's script has loaded (no white flash);
// closet-app.tsx keeps following it after that.
const THEME = "try{if(matchMedia('(prefers-color-scheme: dark)').matches)document.documentElement.classList.add('dark')}catch(e){}";

export default function RootLayout({
  children,
}: Readonly<{
  children: React.ReactNode;
}>) {
  return (
    // THEME may add "dark" to its class before React hydrates it
    <html lang="en" className={`${geistSans.variable} ${geistMono.variable}`} suppressHydrationWarning>
      <head>
        <script dangerouslySetInnerHTML={{ __html: THEME }} />
      </head>
      <body
        className="antialiased"
      >
        {children}
      </body>
    </html>
  );
}
