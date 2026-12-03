import type { MetadataRoute } from "next";

// "Add to home screen" on a phone: the same name and mark as the Android app.
export default function manifest(): MetadataRoute.Manifest {
  return {
    name: "Ambara",
    short_name: "Ambara",
    description: "What to wear today and tomorrow, from your own closet and your own weather.",
    start_url: "/",
    display: "standalone",
    background_color: "#111111",
    theme_color: "#111111",
    icons: [
      { src: "/icon-192.png", sizes: "192x192", type: "image/png" },
      { src: "/icon-512.png", sizes: "512x512", type: "image/png" },
      { src: "/icon-maskable-512.png", sizes: "512x512", type: "image/png", purpose: "maskable" },
    ],
  };
}
