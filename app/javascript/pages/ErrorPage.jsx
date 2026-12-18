import { Alert, AlertDescription, AlertTitle } from "@jumpseller/admin-ui/alert";

export default function ErrorPage({ title, message }) {
  return (
    <main className="page">
      <Alert variant="destructive">
        <AlertTitle>{title}</AlertTitle>
        <AlertDescription>{message}</AlertDescription>
      </Alert>
    </main>
  );
}
