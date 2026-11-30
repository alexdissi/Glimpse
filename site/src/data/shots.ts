export type DocKind = "pricing" | "invoice" | "terminal" | "chart" | "chat" | "docs";

export interface DemoShot {
  name: string;
  app: string;
  window: string;
  time: string;
  kind: DocKind;
  size: string;
  text: string[];
  sensitive?: boolean;
}

export const shots: DemoShot[] = [
  { name: "safari-lumen-pricing", app: "Safari", window: "Lumen Pricing", time: "14:49", kind: "pricing", size: "2560 × 1600", text: ["Lumen", "Pricing that scales with your team", "Start free. Upgrade when you need analytics and SSO.", "Starter $0", "Team $12 per seat / month", "Enterprise Custom"] },
  { name: "preview-invoice-details", app: "Preview", window: "INV-0042.pdf", time: "14:09", kind: "invoice", size: "2560 × 1600", sensitive: true, text: ["Invoice INV-0042", "Acme Studio, Paris", "hello@acme.studio", "Billed to Northwind Labs", "Design retainer — November 1,800.00 EUR", "Total due 2,400.00 EUR"] },
  { name: "terminal-error-building", app: "Terminal", window: "northwind-web", time: "13:29", kind: "terminal", size: "2560 × 1600", text: ["$ npm run build", "Creating an optimized production build", "Error: Cannot find module 'sharp'", "Require stack: next.config.js", "npm ERR! code 1"] },
  { name: "safari-northwind-overview", app: "Safari", window: "Northwind Overview", time: "12:49", kind: "chart", size: "2560 × 1600", text: ["Northwind", "Weekly signups", "Signups 4,812 +18%", "Activation 41.2%", "Churn 2.4%"] },
  { name: "slack-release-notes-pricing-build", app: "Slack", window: "release-2-4", time: "12:09", kind: "chat", size: "2560 × 1600", text: ["# release-2-4", "Release notes are ready, can someone check the pricing copy before we ship 2.4?", "The Team plan still says $10, it should be $12 per seat.", "Build is failing on CI, sharp is missing from dependencies.", "Shipping at 11 then."] },
  { name: "safari-ferro-docs-ownership-borrowing-lifetimes", app: "Safari", window: "References and Borrowing", time: "11:29", kind: "docs", size: "2560 × 1600", text: ["Ferro Docs", "References and Borrowing", "A reference is like a pointer", "fn calculate_length(s: &String) -> usize", "We call the action of creating a reference borrowing."] },
];
