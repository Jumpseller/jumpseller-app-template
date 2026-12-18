import AppPage from "../components/AppPage";
import Pager from "../components/Pager";
import SearchBar from "../components/SearchBar";
import { Card, CardContent } from "@jumpseller/admin-ui/card";
import { StatusBadge } from "@jumpseller/admin-ui/status-badge";
import {
  Table,
  TableBody,
  TableCell,
  TableHead,
  TableHeader,
  TableRow,
} from "@jumpseller/admin-ui/table";

const STATUSES = {
  approved: { badge: "success", label: "Approved" },
  pending: { badge: "warning", label: "Pending" },
  disabled: { badge: "neutral", label: "Disabled" },
};

export default function Customers({ customers, query, page, hasNextPage }) {
  return (
    <AppPage
      section="customers"
      title="Customers"
      description={
        <>
          Read from <code>GET /v1/customers.json</code>, or{" "}
          <code>/v1/customers/search.json</code> when you search, in{" "}
          <code>app/controllers/customers_controller.rb</code>. A search also matches the names on a
          customer's addresses, which the list doesn't show.
        </>
      }
    >
      <SearchBar query={query} label="Search customers" placeholder="Search by name or email (include the @)" />

      <Card>
        <CardContent variant={customers.length ? "flush" : "default"}>
          {customers.length ? (
            <Table>
              <TableHeader>
                <TableRow>
                  <TableHead>Name</TableHead>
                  <TableHead>Email</TableHead>
                  <TableHead>Status</TableHead>
                </TableRow>
              </TableHeader>
              <TableBody>
                {customers.map((customer) => (
                  <TableRow key={customer.id}>
                    <TableCell>{customer.name || "—"}</TableCell>
                    <TableCell>{customer.email}</TableCell>
                    <TableCell>
                      <CustomerStatus status={customer.status} />
                    </TableCell>
                  </TableRow>
                ))}
              </TableBody>
            </Table>
          ) : (
            <p className="empty">{query ? `No customers match "${query}".` : "No customers yet."}</p>
          )}
        </CardContent>
      </Card>

      <Pager page={page} hasNextPage={hasNextPage} />
    </AppPage>
  );
}

function CustomerStatus({ status }) {
  const { badge, label } = STATUSES[status] ?? { badge: "neutral", label: status };
  return (
    <StatusBadge status={badge} dot>
      {label}
    </StatusBadge>
  );
}
