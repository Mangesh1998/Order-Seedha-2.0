import type { Metadata } from "next";
import "./globals.css";

export const metadata: Metadata = {
  title: "Order Seedha 2.0 — Kirana Order & Inventory Platform",
  description: "Merchant-first digital grocery ordering and kirana operations platform for Nagpur pilot stores",
};

export default function RootLayout({
  children,
}: Readonly<{
  children: React.ReactNode;
}>) {
  return (
    <html lang="en">
      <body className="min-h-screen bg-stone-50 text-stone-900 antialiased">
        {children}
      </body>
    </html>
  );
}
