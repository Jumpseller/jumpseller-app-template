import { useState } from "react";
import { Button } from "@jumpseller/admin-ui/button";
import { Checkbox } from "@jumpseller/admin-ui/checkbox";
import { Input } from "@jumpseller/admin-ui/input";
import { StatusBadge } from "@jumpseller/admin-ui/status-badge";
import { apiFetch } from "../lib/api";

const STOCK_HELP = "Stock is the total across your stock locations. A new value is saved to the main location.";

export default function ProductForm({ product, onSaved, onCancel }) {
  const rows = product.hasVariants
    ? product.variants.map((variant) => ({
        item: variant,
        label: variant.label,
        path: `/products/${product.id}/variants/${variant.id}`,
        resource: "variant",
        onSaved: (response) => onSaved(response.product ?? withVariant(product, response.variant)),
      }))
    : [
        {
          item: product,
          label: product.name,
          path: `/products/${product.id}`,
          resource: "product",
          onSaved: (response) => onSaved(response.product),
        },
      ];

  return (
    <div className="product-form">
      <div className="price-table" role="table" aria-label="Price and stock">
        <div className="price-row price-head" role="row">
          <span role="columnheader">{product.hasVariants ? "Variant" : "Product"}</span>
          <span role="columnheader">Price{product.currency ? ` (${product.currency})` : ""}</span>
          <span role="columnheader">Stock</span>
          <span role="columnheader">Unlimited</span>
          <span role="columnheader" />
        </div>
        {rows.map((row) => (
          <PriceAndStockRow key={`${row.resource}-${row.item.id}`} {...row} />
        ))}
      </div>
      <p className="form-note">{STOCK_HELP}</p>
      {onCancel && (
        <div className="form-actions">
          <Button type="button" variant="outline" onClick={onCancel}>
            Close
          </Button>
        </div>
      )}
    </div>
  );
}

export function SaveEndpoint({ product }) {
  if (product.hasVariants) {
    return (
      <>
        Each variant has its own price and stock, saved with{" "}
        <code>PUT /v1/products/{product.id}/variants/:id.json</code>.
      </>
    );
  }
  return (
    <>
      Saved with <code>PUT /v1/products/{product.id}.json</code>.
    </>
  );
}

function PriceAndStockRow({ item, label, path, resource, onSaved }) {
  const form = usePriceAndStock({ item, path, resource, onSaved });

  return (
    <form className="price-row" role="row" onSubmit={form.save}>
      <span role="cell">
        <span className="price-label">{label}</span>
        {item.sku && <span className="muted">{item.sku}</span>}
      </span>
      <span role="cell">
        <Input
          aria-label={`Price of ${label}`}
          type="number"
          inputMode="decimal"
          min="0"
          step="any"
          required
          disabled={form.saving}
          value={form.price}
          onChange={(event) => form.setPrice(event.target.value)}
        />
      </span>
      <span role="cell">
        <Input
          aria-label={`Stock of ${label}`}
          type="number"
          inputMode="numeric"
          min="0"
          step="1"
          required={!form.stockUnlimited}
          disabled={form.saving || form.stockUnlimited}
          value={form.stock}
          onChange={(event) => form.setStock(event.target.value)}
        />
      </span>
      <span role="cell" className="price-unlimited">
        <Checkbox
          aria-label={`Unlimited stock for ${label}`}
          disabled={form.saving}
          checked={form.stockUnlimited}
          onCheckedChange={(checked) => form.setStockUnlimited(checked === true)}
        />
      </span>
      <span role="cell" className="price-actions">
        {form.saved && (
          <StatusBadge status="success" dot>
            Saved
          </StatusBadge>
        )}
        <Button type="submit" size="sm" disabled={form.saving}>
          {form.saving ? "Saving…" : "Save"}
        </Button>
      </span>
      {form.error && (
        <p className="price-error" role="alert">
          {form.error}
        </p>
      )}
      {form.notice && (
        <p className="price-notice" role="status">
          {form.notice}
        </p>
      )}
    </form>
  );
}

function withVariant(product, saved) {
  return {
    ...product,
    variants: product.variants.map((variant) => (variant.id === saved.id ? saved : variant)),
  };
}

function fieldsFrom(item) {
  return {
    price: String(item.price ?? ""),
    stock: String(item.stock ?? 0),
    stockUnlimited: Boolean(item.stockUnlimited),
  };
}

function usePriceAndStock({ item, path, resource, onSaved }) {
  const [loaded, setLoaded] = useState(() => fieldsFrom(item));
  const [price, setPrice] = useState(loaded.price);
  const [stock, setStock] = useState(loaded.stock);
  const [stockUnlimited, setStockUnlimited] = useState(loaded.stockUnlimited);
  const [saving, setSaving] = useState(false);
  const [error, setError] = useState(null);
  const [saved, setSaved] = useState(false);
  const [notice, setNotice] = useState(null);

  const edit = (setter) => (value) => {
    setSaved(false);
    setError(null);
    setNotice(null);
    setter(value);
  };

  const changes = () => {
    const body = {};
    if (price !== loaded.price) body.price = price;
    if (stockUnlimited !== loaded.stockUnlimited) body.stock_unlimited = stockUnlimited;
    if (!stockUnlimited && stock !== loaded.stock) body.stock = stock;
    return body;
  };

  const save = async (event) => {
    event.preventDefault();
    const body = changes();
    if (Object.keys(body).length === 0) {
      setError("Nothing changed yet.");
      return;
    }
    setSaving(true);
    setError(null);
    setNotice(null);
    setSaved(false);
    try {
      const response = await apiFetch(path, { method: "PUT", body: { [resource]: body } });
      const savedFields = fieldsFrom(response[resource]);
      setLoaded(savedFields);
      setPrice(savedFields.price);
      setStock(savedFields.stock);
      setStockUnlimited(savedFields.stockUnlimited);
      setSaved(true);
      setNotice(
        body.price !== undefined && Number(body.price) !== Number(savedFields.price)
          ? `Jumpseller stored the price as ${savedFields.price}, not ${body.price}.`
          : null,
      );
      onSaved(response);
    } catch (failure) {
      setError(failure.body?.error ?? "This couldn't be saved. Try again.");
    } finally {
      setSaving(false);
    }
  };

  return {
    price,
    stock,
    stockUnlimited,
    saving,
    error,
    saved,
    notice,
    setPrice: edit(setPrice),
    setStock: edit(setStock),
    setStockUnlimited: edit(setStockUnlimited),
    save,
  };
}

const STATUSES = {
  available: { badge: "success", label: "Available" },
  "not-available": { badge: "warning", label: "Not available" },
  disabled: { badge: "neutral", label: "Disabled" },
};

export function ProductStatus({ status }) {
  const { badge, label } = STATUSES[status] ?? { badge: "neutral", label: status };
  return (
    <StatusBadge status={badge} dot>
      {label}
    </StatusBadge>
  );
}

export function formatPrice({ price, currency }) {
  if (price == null) return "—";
  if (!currency) return String(price);
  return new Intl.NumberFormat(undefined, { style: "currency", currency }).format(price);
}

export function formatStock({ stock, stockUnlimited, hasVariants }) {
  if (hasVariants) return "Per variant";
  if (stockUnlimited) return "Unlimited";
  return String(stock ?? 0);
}
