import type { MetadataRoute } from "next";

export default function manifest(): MetadataRoute.Manifest {
  return {
    name: "Magnetic strength",
    short_name: "Field",
    description: "Modeled geomagnetic field strength at your location.",
    start_url: "/",
    display: "standalone",
    background_color: "#e6dfd2",
    theme_color: "#1c2430",
  };
}
