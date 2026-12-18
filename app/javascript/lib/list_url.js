import { withStoreId } from "./api";

export function showList(changes) {
  const url = new URL(window.location.href);
  Object.entries(changes).forEach(([name, value]) => {
    if (value === null || value === undefined || value === "") {
      url.searchParams.delete(name);
    } else {
      url.searchParams.set(name, value);
    }
  });
  window.location.assign(withStoreId(url.pathname + url.search));
}
