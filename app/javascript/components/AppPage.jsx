import { Link } from "@jumpseller/admin-ui/link";
import { withStoreId } from "../lib/api";

const SECTIONS = [
  ["home", "Home", "/"],
  ["products", "Products", "/products"],
  ["orders", "Orders", "/orders"],
  ["customers", "Customers", "/customers"],
  ["storefront_script", "Storefront script", "/storefront_script"],
];

export default function AppPage({ section, title, description, navigation = true, children }) {
  return (
    <main className="page">
      {navigation && (
        <nav className="app-nav" aria-label="App sections">
          {SECTIONS.map(([key, label, path]) => (
            <Link
              key={key}
              href={withStoreId(path)}
              aria-current={key === section ? "page" : undefined}
            >
              {label}
            </Link>
          ))}
        </nav>
      )}
      <header className="page-header">
        <h1>{title}</h1>
        {description && <p>{description}</p>}
      </header>
      {children}
    </main>
  );
}
