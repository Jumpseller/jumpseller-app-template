import { useEffect, useState } from "react";
import AppPage from "../components/AppPage";
import CopyButton from "../components/CopyButton";
import { apiFetch } from "../lib/api";
import { Alert, AlertDescription, AlertTitle } from "@jumpseller/admin-ui/alert";
import { AppDialog } from "@jumpseller/admin-ui/app-dialog";
import { Badge } from "@jumpseller/admin-ui/badge";
import { Button } from "@jumpseller/admin-ui/button";
import {
  Card,
  CardContent,
  CardDescription,
  CardHeader,
  CardTitle,
} from "@jumpseller/admin-ui/card";
import { StatusBadge } from "@jumpseller/admin-ui/status-badge";
import {
  Table,
  TableBody,
  TableCell,
  TableHead,
  TableHeader,
  TableRow,
} from "@jumpseller/admin-ui/table";

const STORE_FIELDS = [
  ["code", "Store code"],
  ["email", "Email"],
  ["country", "Country"],
  ["currency", "Currency"],
  ["timezone", "Timezone"],
  ["subscription_plan", "Plan"],
];

export default function Home({ store, scopes, handledEvents, webhooks, deliveries }) {
  const [opened, setOpened] = useState(null);

  return (
    <AppPage
      section="home"
      title={`Your app is connected to ${store.name}`}
      description={
        <>
          This page lives in <code>app/javascript/pages/Home.jsx</code> and its
          data comes from <code>app/controllers/home_controller.rb</code>.
        </>
      }
    >

      <Alert variant="success">
        <AlertTitle>Everything is wired up</AlertTitle>
        <AlertDescription>
          OAuth, API calls and webhooks work. Edit a product in your Jumpseller
          admin and reload this page to see the product_updated webhook arrive.
        </AlertDescription>
      </Alert>

      <Card>
        <CardHeader>
          <CardTitle>Store</CardTitle>
          <CardDescription>
            Read live from <code>GET /v1/store/info.json</code>.
          </CardDescription>
        </CardHeader>
        <CardContent>
          <dl className="details">
            {STORE_FIELDS.map(([key, label]) => (
              <div key={key}>
                <dt>{label}</dt>
                <dd>{store[key] || "—"}</dd>
              </div>
            ))}
          </dl>
        </CardContent>
      </Card>

      <Card>
        <CardHeader>
          <CardTitle>Granted scopes</CardTitle>
          <CardDescription>
            Set in <code>JUMPSELLER_SCOPES</code> in your <code>.env</code>.
          </CardDescription>
        </CardHeader>
        <CardContent>
          <div className="chips">
            {scopes.map((scope) => (
              <Badge key={scope} variant="secondary">
                {scope}
              </Badge>
            ))}
          </div>
        </CardContent>
      </Card>

      <Card>
        <CardHeader divided>
          <CardTitle>Webhooks</CardTitle>
          <CardDescription>
            One per handler in <code>app/webhook_handlers/</code>, registered
            on install.
          </CardDescription>
        </CardHeader>
        <CardContent variant="flush">
          <Table>
            <TableHeader>
              <TableRow>
                <TableHead>Event</TableHead>
                <TableHead>Status</TableHead>
              </TableRow>
            </TableHeader>
            <TableBody>
              {handledEvents.map((event) => {
                const registered = webhooks.some(
                  (webhook) => webhook.event === event && webhook.registered,
                );
                return (
                  <TableRow key={event}>
                    <TableCell>{event}</TableCell>
                    <TableCell>
                      <StatusBadge status={registered ? "success" : "warning"} dot>
                        {registered ? "Registered" : "Pending"}
                      </StatusBadge>
                    </TableCell>
                  </TableRow>
                );
              })}
            </TableBody>
          </Table>
        </CardContent>
      </Card>

      <Card>
        <CardHeader divided>
          <CardTitle>Recent webhook deliveries</CardTitle>
          <CardDescription>
            Click an event to see what Jumpseller sent. The app keeps the payloads of the last 10 deliveries.
          </CardDescription>
        </CardHeader>
        <CardContent variant={deliveries.length ? "flush" : "default"}>
          {deliveries.length ? (
            <Table>
              <TableHeader>
                <TableRow>
                  <TableHead>Event</TableHead>
                  <TableHead>Received</TableHead>
                  <TableHead>Status</TableHead>
                </TableRow>
              </TableHeader>
              <TableBody>
                {deliveries.map((delivery) => (
                  <TableRow key={delivery.id}>
                    <TableCell>
                      {delivery.hasPayload ? (
                        <Button variant="link-primary" onClick={() => setOpened(delivery)}>
                          {delivery.event}
                        </Button>
                      ) : (
                        delivery.event
                      )}
                    </TableCell>
                    <TableCell>{new Date(delivery.receivedAt).toLocaleString()}</TableCell>
                    <TableCell>
                      <DeliveryStatus delivery={delivery} />
                    </TableCell>
                  </TableRow>
                ))}
              </TableBody>
            </Table>
          ) : (
            <p className="empty">No webhooks received yet.</p>
          )}
        </CardContent>
      </Card>
      <AppDialog
        open={opened !== null}
        onOpenChange={(open) => open || setOpened(null)}
        title={opened ? `${opened.event} payload` : "Payload"}
        description={opened ? `Received ${new Date(opened.receivedAt).toLocaleString()}` : null}
        size="3xl"
      >
        {opened && <DeliveryPayload key={opened.id} delivery={opened} />}
      </AppDialog>
    </AppPage>
  );
}

function DeliveryPayload({ delivery }) {
  const [details, setDetails] = useState(null);
  const [error, setError] = useState(null);

  useEffect(() => {
    apiFetch(`/webhook_deliveries/${delivery.id}`)
      .then(setDetails)
      .catch((failure) => setError(failure.body?.error ?? "The payload couldn't be loaded."));
  }, [delivery.id]);

  if (error) return <p className="empty">{error}</p>;
  if (!details) return <p className="empty">Loading…</p>;

  return (
    <>
      {details.error && (
        <Alert variant="destructive">
          <AlertTitle>The handler failed</AlertTitle>
          <AlertDescription>{details.error}</AlertDescription>
        </Alert>
      )}
      {details.payload ? (
        <div className="payload-box">
          <pre className="payload">{JSON.stringify(details.payload, null, 2)}</pre>
          <CopyButton className="payload-copy" text={JSON.stringify(details.payload, null, 2)} />
        </div>
      ) : (
        <p className="empty">This payload is no longer kept.</p>
      )}
    </>
  );
}

function DeliveryStatus({ delivery }) {
  const { badge, label } = DELIVERY_STATUSES[delivery.status] ?? DELIVERY_STATUSES.queued;
  return (
    <StatusBadge status={badge} dot>
      {label}
    </StatusBadge>
  );
}

const DELIVERY_STATUSES = {
  processed: { badge: "success", label: "Processed" },
  retrying: { badge: "warning", label: "Retrying" },
  failed: { badge: "destructive", label: "Failed" },
  queued: { badge: "neutral", label: "Queued" },
};
