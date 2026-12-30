import "./style.css";
export const metadata = { title: "Mochira · Community", icons: { icon: "/mochira.svg" } };
export default function Root({ children }: { children: React.ReactNode }) {
  return (
    <html lang="en">
      <body>{children}</body>
    </html>
  );
}
