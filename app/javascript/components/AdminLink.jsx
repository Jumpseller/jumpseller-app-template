import { Link } from "@jumpseller/admin-ui/link";

export default function AdminLink({ adminUrl, path, children }) {
  if (!adminUrl) return children;

  return (
    <Link href={`${adminUrl}/${path}`} target="_top">
      {children}
    </Link>
  );
}
