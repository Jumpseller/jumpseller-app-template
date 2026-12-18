import "./application.css";
import { createRoot } from "react-dom/client";
import { pages } from "./pages";

document.querySelectorAll("[data-react-component]").forEach((element) => {
  const Page = pages[element.dataset.reactComponent];
  if (!Page) {
    console.error(`Unknown page component: ${element.dataset.reactComponent}`);
    return;
  }

  const props = JSON.parse(element.dataset.props || "{}");
  createRoot(element).render(<Page {...props} />);
});
