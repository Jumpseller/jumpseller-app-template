import { useState } from "react";
import AppPage from "../components/AppPage";
import ProductForm, { ProductStatus, SaveEndpoint, formatPrice, formatStock } from "../components/ProductForm";
import { Alert, AlertDescription, AlertTitle } from "@jumpseller/admin-ui/alert";
import {
  Card,
  CardContent,
  CardDescription,
  CardHeader,
  CardTitle,
} from "@jumpseller/admin-ui/card";
import { Thumb } from "@jumpseller/admin-ui/thumb";
import "./products.css";

export default function ProductPanel({ product, severalSelected }) {
  if (!product) return <NoProduct severalSelected={severalSelected} />;

  return <ProductDetails initialProduct={product} />;
}

function ProductDetails({ initialProduct }) {
  const [product, setProduct] = useState(initialProduct);
  const keepSaved = (saved) => setProduct((current) => ({ ...current, ...saved }));

  const details = [
    ["SKU", product.sku],
    ["Price", formatPrice(product)],
    ["Stock", formatStock(product)],
    ["Type", product.type],
    ["Brand", product.brand],
    ["Categories", product.categories.join(", ")],
    ["Variants", product.variantCount || "None"],
  ];

  return (
    <AppPage
      navigation={false}
      section="products"
      title={product.name}
      description={
        <>
          Jumpseller opens this page from a product in the admin, with{" "}
          <code>product_id</code> in the URL. It lives in{" "}
          <code>app/javascript/pages/ProductPanel.jsx</code>.
        </>
      }
    >
      <Card>
        <CardHeader>
          <div className="product-heading">
            {product.imageUrl && <Thumb src={product.imageUrl} alt="" />}
            <CardTitle>Details</CardTitle>
            <ProductStatus status={product.status} />
          </div>
          <CardDescription>
            Read live from <code>GET /v1/products/{product.id}.json</code>.
          </CardDescription>
        </CardHeader>
        <CardContent>
          <dl className="details">
            {details.map(([label, value]) => (
              <div key={label}>
                <dt>{label}</dt>
                <dd>{value || "—"}</dd>
              </div>
            ))}
          </dl>
        </CardContent>
      </Card>

      <Card>
        <CardHeader>
          <CardTitle>Price and stock</CardTitle>
          <CardDescription>
            <SaveEndpoint product={product} />
          </CardDescription>
        </CardHeader>
        <CardContent>
          <ProductForm product={product} onSaved={keepSaved} />
        </CardContent>
      </Card>
    </AppPage>
  );
}

function NoProduct({ severalSelected }) {
  return (
    <AppPage section="products" title="Product panel" navigation={false}>
      <Alert variant="info">
        <AlertTitle>{severalSelected ? "Several products selected" : "No product selected"}</AlertTitle>
        <AlertDescription>
          {severalSelected
            ? "This page works with one product at a time. Open it from a single product's page in your Jumpseller admin."
            : "Open this page from a product's page in your Jumpseller admin."}
        </AlertDescription>
      </Alert>
    </AppPage>
  );
}
