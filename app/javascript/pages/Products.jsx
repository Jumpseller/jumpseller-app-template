import { useState } from "react";
import AdminLink from "../components/AdminLink";
import AppPage from "../components/AppPage";
import Pager from "../components/Pager";
import SearchBar from "../components/SearchBar";
import ProductForm, { ProductStatus, SaveEndpoint, formatPrice, formatStock } from "../components/ProductForm";
import { AppDialog } from "@jumpseller/admin-ui/app-dialog";
import { Button } from "@jumpseller/admin-ui/button";
import { Card, CardContent } from "@jumpseller/admin-ui/card";
import {
  Table,
  TableBody,
  TableCell,
  TableHead,
  TableHeader,
  TableRow,
} from "@jumpseller/admin-ui/table";
import "./products.css";

export default function Products({ products: initialProducts, query, adminUrl, page, hasNextPage }) {
  const [products, setProducts] = useState(initialProducts);
  const [editing, setEditing] = useState(null);

  const replaceProduct = (saved) => {
    setProducts((current) =>
      current.map((product) => (product.id === saved.id ? saved : product)),
    );
    setEditing((current) => (current?.id === saved.id ? saved : current));
  };

  return (
    <AppPage
      section="products"
      title="Products"
      description={
        <>
          Read with <code>GET /v1/products.json</code>, or{" "}
          <code>/v1/products/search.json</code> when you search, in{" "}
          <code>app/controllers/products_controller.rb</code>.
        </>
      }
    >
      <SearchBar query={query} label="Search products" placeholder="Search by name or SKU" />

      <Card>
        <CardContent variant={products.length ? "flush" : "default"}>
          {products.length ? (
            <Table>
              <TableHeader>
                <TableRow>
                  <TableHead>Product</TableHead>
                  <TableHead>Price</TableHead>
                  <TableHead>Stock</TableHead>
                  <TableHead>Status</TableHead>
                  <TableHead />
                </TableRow>
              </TableHeader>
              <TableBody>
                {products.map((product) => (
                  <TableRow key={product.id}>
                    <TableCell>
                      <div>
                        <AdminLink adminUrl={adminUrl} path={`products/v2/edit/${product.id}`}>
                          {product.name}
                        </AdminLink>
                      </div>
                      {product.sku && <div className="muted">{product.sku}</div>}
                    </TableCell>
                    <TableCell>{formatPrice(product)}</TableCell>
                    <TableCell>{formatStock(product)}</TableCell>
                    <TableCell>
                      <ProductStatus status={product.status} />
                    </TableCell>
                    <TableCell className="row-actions">
                      <Button variant="outline" size="sm" onClick={() => setEditing(product)}>
                        Edit
                      </Button>
                    </TableCell>
                  </TableRow>
                ))}
              </TableBody>
            </Table>
          ) : (
            <p className="empty">{query ? `No products match "${query}".` : "No products on this page."}</p>
          )}
        </CardContent>
      </Card>

      {(page > 1 || hasNextPage) && <Pager page={page} hasNextPage={hasNextPage} />}

      <AppDialog
        open={editing !== null}
        onOpenChange={(open) => open || setEditing(null)}
        title={editing ? `Edit ${editing.name}` : "Edit product"}
        size="3xl"
        description={editing ? <SaveEndpoint product={editing} /> : null}
      >
        {editing && (
          <ProductForm
            key={editing.id}
            product={editing}
            onSaved={replaceProduct}
            onCancel={() => setEditing(null)}
          />
        )}
      </AppDialog>
    </AppPage>
  );
}
