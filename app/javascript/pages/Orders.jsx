import AdminLink from "../components/AdminLink";
import AppPage from "../components/AppPage";
import Pager from "../components/Pager";
import SearchBar from "../components/SearchBar";
import { showList } from "../lib/list_url";
import { Alert, AlertDescription, AlertTitle } from "@jumpseller/admin-ui/alert";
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
import {
  Select,
  SelectContent,
  SelectItem,
  SelectTrigger,
  SelectValue,
} from "@jumpseller/admin-ui/select";

const STATUS_FILTERS = [
  ["all", "All statuses"],
  ["pending_payment", "Pending payment"],
  ["paid", "Paid"],
  ["canceled", "Canceled"],
  ["abandoned", "Abandoned"],
];

const STATUS_BADGES = {
  Paid: "success",
  "Pending Payment": "warning",
  Canceled: "destructive",
};

export default function Orders({ orders, status, query, shortQuery, adminUrl, page, hasNextPage, searchLimited }) {
  return (
    <AppPage
      section="orders"
      title="Orders"
      description={
        <>
          Read from <code>GET /v1/orders.json</code>, or{" "}
          <code>/v1/orders/search.json</code> when you search, in{" "}
          <code>app/controllers/orders_controller.rb</code>, newest first.
          Jumpseller allows 100 order searches an hour per store, shared with the store's other apps, and each
          page or filter change of a search counts as one. A search also matches billing and shipping names, and
          the products in an order, which the list doesn't show.
        </>
      }
    >
      <SearchBar
        query={query ?? shortQuery}
        label="Search orders"
        placeholder="Search by order number, customer name or email"
        minLength={3}
      >
        <Select
          value={status ?? "all"}
          emptyValue="all"
          onValueChange={(value) => showList({ status: value === "all" ? null : value, page: null })}
        >
          <SelectTrigger className="status-filter" aria-label="Status">
            <SelectValue />
          </SelectTrigger>
          <SelectContent>
            {STATUS_FILTERS.map(([value, label]) => (
              <SelectItem key={value} value={value}>
                {label}
              </SelectItem>
            ))}
          </SelectContent>
        </Select>
      </SearchBar>

      {shortQuery && (
        <Alert variant="info">
          <AlertDescription>
            Order searches need at least 3 characters (not counting a leading #), so this list isn't filtered.
          </AlertDescription>
        </Alert>
      )}

      {searchLimited && (
        <Alert variant="warning">
          <AlertTitle>Search limit reached</AlertTitle>
          <AlertDescription>
            Jumpseller allows 100 order searches an hour per store. Try again later, or clear the search to browse
            the list.
          </AlertDescription>
        </Alert>
      )}

      <Card>
        <CardContent variant={orders.length ? "flush" : "default"}>
          {orders.length ? (
            <Table>
              <TableHeader>
                <TableRow>
                  <TableHead>Order</TableHead>
                  <TableHead>Date</TableHead>
                  <TableHead>Customer</TableHead>
                  <TableHead>Status</TableHead>
                  <TableHead>Total</TableHead>
                </TableRow>
              </TableHeader>
              <TableBody>
                {orders.map((order) => (
                  <TableRow key={order.id}>
                    <TableCell>
                      <AdminLink adminUrl={adminUrl} path={`orders/edit/${order.id}`}>
                        #{order.id}
                      </AdminLink>
                    </TableCell>
                    <TableCell>{new Date(order.createdAt).toLocaleDateString()}</TableCell>
                    <TableCell>{order.customer || "—"}</TableCell>
                    <TableCell>
                      <StatusBadge status={STATUS_BADGES[order.status] ?? "neutral"} dot>
                        {order.status}
                      </StatusBadge>
                    </TableCell>
                    <TableCell>{formatMoney(order.total, order.currency)}</TableCell>
                  </TableRow>
                ))}
              </TableBody>
            </Table>
          ) : (
            <p className="empty">{emptyMessage({ query, searchLimited })}</p>
          )}
        </CardContent>
      </Card>

      <Pager page={page} hasNextPage={hasNextPage} />
    </AppPage>
  );
}

function emptyMessage({ query, searchLimited }) {
  if (searchLimited) return "The search didn't run.";
  if (query) return `No orders match "${query}".`;
  return "No orders here yet.";
}

function formatMoney(amount, currency) {
  if (amount == null) return "—";
  if (!currency) return amount;
  return new Intl.NumberFormat(undefined, { style: "currency", currency }).format(amount);
}
