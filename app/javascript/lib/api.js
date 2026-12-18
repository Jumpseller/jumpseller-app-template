const RELOADED_AT_KEY = "jumpseller-app:reloaded-at";
const RELOAD_COOLDOWN_MS = 30_000;

function reloadedRecently() {
  return Date.now() - Number(sessionStorage.getItem(RELOADED_AT_KEY) || 0) < RELOAD_COOLDOWN_MS;
}

function meta(name) {
  return document.querySelector(`meta[name="${name}"]`)?.content;
}

export function withStoreId(path) {
  const url = new URL(path, window.location.origin);
  if (url.origin !== window.location.origin) {
    throw new Error(`withStoreId only builds paths in this app, not ${url.origin}`);
  }
  const storeId = meta("jumpseller-store-id");
  if (storeId) url.searchParams.set("store_id", storeId);
  return url.pathname + url.search + url.hash;
}

export async function apiFetch(path, { method = "GET", body, headers = {} } = {}) {
  const response = await fetch(withStoreId(path), {
    method,
    credentials: "same-origin",
    headers: {
      Accept: "application/json",
      ...(body === undefined ? {} : { "Content-Type": "application/json" }),
      ...(method === "GET" ? {} : { "X-CSRF-Token": meta("csrf-token") }),
      ...headers,
    },
    body: body === undefined ? undefined : JSON.stringify(body),
  });

  if (response.status === 401 && !reloadedRecently()) {
    sessionStorage.setItem(RELOADED_AT_KEY, String(Date.now()));
    window.location.reload();
    throw new Error("The session expired; reloading to log in again.");
  }
  if (!response.ok) {
    const error = new Error(`Request to ${path} failed with HTTP ${response.status}`);
    error.status = response.status;
    error.body = await response.json().catch(() => null);
    throw error;
  }
  const text = await response.text();
  return text ? JSON.parse(text) : null;
}
