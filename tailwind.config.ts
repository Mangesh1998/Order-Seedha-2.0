import type { Config } from "tailwindcss";

const config: Config = {
  content: [
    "./src/pages/**/*.{js,ts,jsx,tsx,mdx}",
    "./src/components/**/*.{js,ts,jsx,tsx,mdx}",
    "./src/app/**/*.{js,ts,jsx,tsx,mdx}",
  ],
  theme: {
    extend: {
      colors: {
        background: "var(--background)",
        foreground: "var(--foreground)",
        kirana: {
          50: "#fdf8f6",
          100: "#f2e8e5",
          500: "#e05326",
          600: "#c73e16",
          700: "#a62e0c",
        },
      },
    },
  },
  plugins: [],
};
export default config;
