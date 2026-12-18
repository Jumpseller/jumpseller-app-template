import { useState } from "react";
import AppPage from "../components/AppPage";
import { apiFetch } from "../lib/api";
import { Alert, AlertDescription, AlertTitle } from "@jumpseller/admin-ui/alert";
import { Button } from "@jumpseller/admin-ui/button";
import {
  Card,
  CardContent,
  CardDescription,
  CardFooter,
  CardHeader,
  CardTitle,
} from "@jumpseller/admin-ui/card";
import { StatusBadge } from "@jumpseller/admin-ui/status-badge";
import "./storefront_script.css";

export default function StorefrontScript(initialState) {
  const [state, setState] = useState(initialState);
  const [pending, setPending] = useState(null);
  const [error, setError] = useState(null);

  async function update(action, method) {
    setPending(action);
    setError(null);
    try {
      setState(await apiFetch("/storefront_script", { method }));
    } catch (failure) {
      setError(failure.body?.error ?? failure.message);
    } finally {
      setPending(null);
    }
  }

  const { scriptUrl, installed, outdatedUrls } = state;
  const anyInstalled = installed || outdatedUrls.length > 0;

  return (
    <AppPage
      section="storefront_script"
      title="Storefront script"
      description={
        <>
          Adds <code>public/storefront.js</code> to every page of the store
          with the JsApps API. This page lives in{" "}
          <code>app/javascript/pages/StorefrontScript.jsx</code> and calls{" "}
          <code>app/controllers/storefront_scripts_controller.rb</code>.
        </>
      }
    >
      {error && (
        <Alert variant="destructive">
          <AlertTitle>Jumpseller refused the change</AlertTitle>
          <AlertDescription>{error}</AlertDescription>
        </Alert>
      )}

      {outdatedUrls.length > 0 && (
        <Alert variant="warning">
          <AlertTitle>An older copy of the script is installed</AlertTitle>
          <AlertDescription>
            It points at an old <code>APP_URL</code> or an older version of{" "}
            <code>storefront.js</code>. Install replaces it with the current
            URL; Remove deletes it.
            <ul className="storefront-script-outdated">
              {outdatedUrls.map((url) => (
                <li key={url}>
                  <code>{url}</code>
                </li>
              ))}
            </ul>
          </AlertDescription>
        </Alert>
      )}

      <Card>
        <CardHeader>
          <CardTitle>Script</CardTitle>
          <CardDescription>
            Visitors of your store see a small notice they can dismiss, and a
            message in the browser console.
          </CardDescription>
        </CardHeader>
        <CardContent>
          <dl className="details storefront-script-details">
            <div>
              <dt>Status</dt>
              <dd>
                <StatusBadge status={installed ? "success" : "neutral"} dot>
                  {installed ? "Installed" : "Not installed"}
                </StatusBadge>
              </dd>
            </div>
            <div>
              <dt>URL</dt>
              <dd>
                <code className="storefront-script-url">{scriptUrl}</code>
              </dd>
            </div>
          </dl>
        </CardContent>
        <CardFooter className="storefront-script-actions">
          <Button
            onClick={() => update("install", "POST")}
            disabled={pending !== null || installed}
          >
            {pending === "install" ? "Installing…" : "Install"}
          </Button>
          <Button
            variant="outline-destructive"
            onClick={() => update("remove", "DELETE")}
            disabled={pending !== null || !anyInstalled}
          >
            {pending === "remove" ? "Removing…" : "Remove"}
          </Button>
        </CardFooter>
      </Card>
    </AppPage>
  );
}
